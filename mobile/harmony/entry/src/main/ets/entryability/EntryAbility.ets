import { common, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import nativeApp from 'libentry.so';

const PLUGIN_TAG: string = 'PhotoCraftSwift';

export default class EntryAbility extends UIAbility {
  private picking: boolean = false;

  onCreate(want: Want): void {
    // The Swift runtime schedules every render after the first on the N-API uv
    // loop's main queue, which only pumps once this context is attached.
    if (!nativeApp.attachNativeAPI(this.context)) {
      hilog.error(0x0000, PLUGIN_TAG, 'could not attach the ability context');
    }
    // The shared tree keeps its project library under the ability's files
    // directory; the native host needs it before the page mounts.
    nativeApp.setAppDataDir(this.context.filesDir);
    void this.backfillThumbnails();
    // The shared SwiftUI tree's `pc_ui_bridge_request` lands here. Answering
    // true means a picker was actually started; every other request keeps its
    // failure rather than claiming a dialog the user never saw.
    nativeApp.registerUiRequest((what: string): boolean => {
      if (what !== 'open' && what !== 'photo' && what !== 'library-select' &&
          what !== 'batch-select' && what !== 'photo-layer') return false;
      void this.pickAndOpen(what);
      return true;
    });
    // The shared tree exports a finished render to a sandbox JPEG and asks the
    // ability to put it in the photo library. The media library grants write
    // access through its own dialog, so the save is asynchronous.
    nativeApp.registerPublishImage((path: string): boolean => {
      void this.saveToGallery(path);
      return true;
    });
    // The shared SwiftUI tree is the only editor now; `want` is kept in the
    // signature for the UIAbility lifecycle. The old `--ps shell true`
    // launch flag is a no-op and still opens the same page.
  }

  /// A picker URI is not a filesystem path. Copy the bytes into the app's own
  /// files directory so the shared code can keep a plain path, the same shape
  /// the Android host hands over after its scoped picker.
  private async copyIntoApp(uri: string, index: number): Promise<string> {
    const dir: string = `${this.context.filesDir}/picked`;
    try {
      fileIo.mkdirSync(dir, true);
    } catch (_) {
      // Already there.
    }
    const target: string = `${dir}/${Date.now()}-${index}.jpg`;
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      fileIo.copyFileSync(file.fd, target);
    } finally {
      fileIo.closeSync(file);
    }
    return target;
  }

  /// Android reports an empty result when its multi-picker is cancelled, and
  /// the shared Swift code uses that to clear `library.importing` /
  /// `batch.importing`. Harmony's picker either returns no URIs or throws on
  /// cancel; answer through the same batch callback so the card does not stay
  /// stuck at "正在导入…" after the user backs out.
  private reportMultiCancelled(what: string): void {
    if (what !== 'library-select' && what !== 'batch-select') return;
    nativeApp.pickedBatch(JSON.stringify({ paths: [], library: what === 'library-select' }));
  }

  private async pickAndOpen(what: string): Promise<void> {
    if (this.picking) return;
    this.picking = true;
    try {
      if (what === 'open') {
        const options = new picker.DocumentSelectOptions();
        options.maxSelectNumber = 1;
        const context = this.context as common.UIAbilityContext;
        const uris = await new picker.DocumentViewPicker(context).select(options);
        const uri = uris[0];
        if (!uri) return;
        const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
        try {
          const code = nativeApp.pickedDocumentFd(file.fd);
          hilog.info(0x0000, PLUGIN_TAG, `picked document: fd=${file.fd} engine=${code}`);
        } finally {
          fileIo.closeSync(file);
        }
        return;
      }

      const multi = what === 'library-select' || what === 'batch-select';
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = multi ? 30 : 1;
      const selection = await new photoAccessHelper.PhotoViewPicker().select(options);
      const uris = selection.photoUris;
      if (uris.length === 0) {
        this.reportMultiCancelled(what);
        return;
      }

      if (what === 'photo') {
        // The engine duplicates the descriptor, so closing here is safe.
        const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
        try {
          const code = nativeApp.pickedImageFd(file.fd);
          hilog.info(0x0000, PLUGIN_TAG, `picked image: fd=${file.fd} engine=${code}`);
        } finally {
          fileIo.closeSync(file);
        }
        return;
      }
      if (what === 'photo-layer') {
        const path = await this.copyIntoApp(uris[0], 0);
        await this.makeThumbnail(path);
        const code = nativeApp.pickedPhotoLayer(path);
        hilog.info(0x0000, PLUGIN_TAG, `picked photo layer: ${path} engine=${code}`);
        return;
      }

      const paths: string[] = [];
      for (let i = 0; i < uris.length; i++) {
        const path: string = await this.copyIntoApp(uris[i], i);
        await this.makeThumbnail(path);
        paths.push(path);
      }
      const payload = JSON.stringify({ paths: paths, library: what === 'library-select' });
      const code = nativeApp.pickedBatch(payload);
      hilog.info(0x0000, PLUGIN_TAG, `picked ${what}: ${paths.length} paths engine=${code}`);
    } catch (error) {
      hilog.error(0x0000, PLUGIN_TAG, `picker failed for ${what}: ${JSON.stringify(error)}`);
      this.reportMultiCancelled(what);
    } finally {
      this.picking = false;
    }
  }

  /// The shared editor renders the document to a JPEG inside the app sandbox,
  /// then calls here. The photo library grants write access through a system
  /// dialog, so the app copies the sandbox file into the URI it hands back.
  private async saveToGallery(path: string): Promise<void> {
    try {
      const helper = photoAccessHelper.getPhotoAccessHelper(this.context);
      const sourceUri = fileUri.getUriFromPath(path);
      const config: photoAccessHelper.PhotoCreationConfig = {
        title: `PhotoCraft-${Date.now()}`,
        fileNameExtension: 'jpg',
        photoType: photoAccessHelper.PhotoType.IMAGE,
      };
      const targets = await helper.showAssetsCreationDialog([sourceUri], [config]);
      if (targets.length === 0) {
        hilog.info(0x0000, PLUGIN_TAG, `save to gallery cancelled: ${path}`);
        return;
      }
      const source = await fileIo.open(sourceUri, fileIo.OpenMode.READ_ONLY);
      try {
        const target = await fileIo.open(targets[0], fileIo.OpenMode.WRITE_ONLY);
        try {
          fileIo.copyFileSync(source.fd, target.fd);
        } finally {
          fileIo.closeSync(target);
        }
      } finally {
        fileIo.closeSync(source);
      }
      hilog.info(0x0000, PLUGIN_TAG, `saved to gallery: ${targets[0]}`);
    } catch (error) {
      hilog.error(0x0000, PLUGIN_TAG, `save to gallery failed: ${JSON.stringify(error)}`);
    }
  }

  /// The shared library lists a photo only when `<path>.thumb.jpg` exists, the
  /// same contract iOS and Android satisfy when they import. Harmony used to
  /// copy the bytes and stop, so every grid cell fell back to the placeholder.
  /// Decode at a bounded size with ImageKit and write the JPEG beside the
  /// original; a failure leaves the cell on its placeholder instead of blocking
  /// the import.
  private async makeThumbnail(path: string): Promise<void> {
    const thumb: string = `${path}.thumb.jpg`;
    if (fileIo.accessSync(thumb)) return;
    let source: image.ImageSource | undefined;
    try {
      const input = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
      try {
        source = image.createImageSource(input.fd);
        const info = await source.getImageInfo();
        const width: number = info.size.width;
        const height: number = info.size.height;
        if (width <= 0 || height <= 0) return;
        const scale: number = Math.max(width, height) > 512
          ? 512 / Math.max(width, height) : 1;
        const pixelMap = await source.createPixelMap({
          desiredSize: {
            width: Math.max(1, Math.round(width * scale)),
            height: Math.max(1, Math.round(height * scale)),
          },
        });
        try {
          const packer = image.createImagePacker();
          try {
            const bytes = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 82 });
            const output = await fileIo.open(thumb,
              fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
            try {
              fileIo.writeSync(output.fd, bytes);
            } finally {
              fileIo.closeSync(output);
            }
          } finally {
            await packer.release();
          }
        } finally {
          await pixelMap.release();
        }
      } finally {
        fileIo.closeSync(input);
      }
    } catch (error) {
      hilog.warn(0x0000, PLUGIN_TAG, `thumbnail unavailable for ${path}: ${JSON.stringify(error)}`);
    } finally {
      if (source !== undefined) await source.release();
    }
  }

  /// Photos imported before thumbnails existed keep their placeholder forever
  /// otherwise; fill the gaps once per launch, off the picker path.
  private async backfillThumbnails(): Promise<void> {
    const dir: string = `${this.context.filesDir}/picked`;
    try {
      for (const name of fileIo.listFileSync(dir)) {
        if (!name.endsWith('.jpg') || name.endsWith('.thumb.jpg')) continue;
        await this.makeThumbnail(`${dir}/${name}`);
      }
    } catch (_) {
      // No picked directory yet: nothing to backfill.
    }
  }

  onDestroy(): void {
    nativeApp.detachNativeAPI(this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/SwiftShell');
  }
}
