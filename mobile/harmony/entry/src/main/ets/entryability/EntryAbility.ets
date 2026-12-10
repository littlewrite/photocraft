import { UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import nativeApp from 'libentry.so';

export default class EntryAbility extends UIAbility {
  private swiftShell: boolean = false;

  onCreate(want: Want): void {
    // The Swift runtime schedules every render after the first on the N-API uv
    // loop's main queue, which only pumps once this context is attached.
    if (!nativeApp.attachNativeAPI(this.context)) {
      hilog.error(0x0000, 'PhotoCraftSwift', 'could not attach the ability context');
    }
    // The shared tree keeps its project library under the ability's files
    // directory; the native host needs it before the page mounts.
    nativeApp.setAppDataDir(this.context.filesDir);
    // `--ps shell true` opens the shared SwiftUI tree. The ArkUI editor stays
    // the default page until the panels are replaced one by one.
    this.swiftShell = want.parameters?.['shell'] === 'true';
  }

  onDestroy(): void {
    nativeApp.detachNativeAPI(this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent(this.swiftShell ? 'pages/SwiftShell' : 'pages/Index');
  }
}
