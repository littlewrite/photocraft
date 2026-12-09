import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import native from 'libentry.so';

interface Reply {
  ok: boolean;
  error?: string;
}

interface Layer {
  id: number;
  name: string;
  kind: string;
  active: boolean;
}

interface LayerList {
  activeLayer: number;
  layers: Layer[];
}

interface LayersReply {
  ok: boolean;
  result?: LayerList;
}

interface DocumentDimensions {
  docWidth: number;
  docHeight: number;
}

interface ViewReply {
  ok: boolean;
  result?: DocumentDimensions;
}

interface TransformParams {
  layer: number;
  scaleX: number;
  scaleY: number;
  rotate: number;
}

interface BrightnessParams {
  brightness: number;
  contrast: number;
}

interface TextParams {
  x: number;
  y: number;
  size: number;
  text: string;
}

interface LayerParams {
  layer: number;
}

const ACCENT: string = '#FF5A00';
const CANVAS_BG: string = '#101214';
const CHROME_BG: string = '#101214';
const CONTROL_BG: string = '#1C1F24';
const LABEL: string = '#F2F2F2';
const SECONDARY: string = '#9E9E9E';
const HAIRLINE: string = '#202226';
const WARM: string = '#F4F3F1';
const INK: string = '#1C1C1E';
const MUTED: string = '#8E8E93';
const DANGER: string = '#B3261E';

enum ToolPanel {
  None,
  Layers,
  Edit,
  Color,
  Text
}

@Entry
@Component
struct Index {
  @State editing: boolean = false;
  @State hasPhoto: boolean = false;
  @State picking: boolean = false;
  @State panel: ToolPanel = ToolPanel.None;
  @State dimensions: string = '';
  @State status: string = '';
  @State layers: Layer[] = [];
  @State activeLayer: number = 0;
  @State caption: string = '';
  @State brightnessValue: number = 0;
  @State contrastValue: number = 0;
  // 编辑 defaults to 旋转: cropping has no engine path in this host yet, so the
  // 裁剪 entry stays visibly disabled.
  @State editEntry: number = 1;
  // 调色 defaults to 光效; 色彩/细节/光线矫正 wait for their engine paths.
  @State colorEntry: number = 0;
  @State keyboardHeight: number = 0;
  private editorWindow?: window.Window;
  private previousKeyboardMode: KeyboardAvoidMode = KeyboardAvoidMode.OFFSET;
  private onKeyboardHeightChange = (heightPx: number): void => {
    this.keyboardHeight = this.getUIContext().px2vp(heightPx);
  };
  private frameTimer: number = -1;
  private previewPending: boolean = false;

  aboutToAppear(): void {
    const uiContext = this.getUIContext();
    const context = uiContext.getHostContext() as common.UIAbilityContext;
    this.editorWindow = context.windowStage.getMainWindowSync();
    // Move the text panel above the keyboard while keeping the canvas in place.
    this.previousKeyboardMode = uiContext.getKeyboardAvoidMode();
    uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.NONE);
    this.editorWindow.on('keyboardHeightChange', this.onKeyboardHeightChange);
  }

  aboutToDisappear(): void {
    this.editorWindow?.off('keyboardHeightChange', this.onKeyboardHeightChange);
    this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
    if (this.frameTimer !== -1) clearTimeout(this.frameTimer);
    this.frameTimer = -1;
    this.previewPending = false;
  }

  onBackPress(): boolean {
    if (this.panel !== ToolPanel.None) {
      this.selectPanel(ToolPanel.None);
      return true;
    }
    if (this.editing) {
      this.leaveEditor();
      return true;
    }
    return false;
  }

  private async choosePhoto(fromFiles: boolean): Promise<void> {
    if (this.picking) return;
    this.picking = true;
    this.status = '';
    try {
      let uri: string | undefined;
      if (fromFiles) {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const options = new picker.DocumentSelectOptions();
        options.maxSelectNumber = 1;
        const uris = await new picker.DocumentViewPicker(context).select(options);
        uri = uris[0];
      } else {
        const options = new photoAccessHelper.PhotoSelectOptions();
        options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
        options.maxSelectNumber = 1;
        const selection = await new photoAccessHelper.PhotoViewPicker().select(options);
        uri = selection.photoUris[0];
      }
      if (!uri) return;
      if (native.ready() !== 1) {
        this.status = '画布暂不可用，请重试';
        return;
      }
      const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        if (native.openPhoto(file.fd) !== 0) {
          this.status = '无法打开这张照片';
          return;
        }
      } finally {
        fileIo.closeSync(file);
      }
      this.panel = ToolPanel.None;
      this.hasPhoto = true;
      this.editing = true;
      this.refreshDocument();
      this.requestFrame();
    } catch (_) {
      this.status = '无法打开相册或读取所选文件';
    } finally {
      this.picking = false;
    }
  }

  private refreshDocument(): void {
    const view = JSON.parse(native.view()) as ViewReply;
    if (view.ok && view.result) {
      this.dimensions = `${view.result.docWidth} × ${view.result.docHeight}`;
    }
    const layers = JSON.parse(native.execute('layer.list', '{}', false)) as LayersReply;
    if (layers.ok && layers.result) {
      this.activeLayer = layers.result.activeLayer;
      this.layers = layers.result.layers;
    }
  }

  private requestFrame(): void {
    this.previewPending = native.beginPreview() === 0;
    this.scheduleFrame();
  }

  private scheduleFrame(): void {
    if (this.frameTimer !== -1) return;
    this.frameTimer = setTimeout(() => {
      this.frameTimer = -1;
      if (native.ready() !== 1) return;
      let result: number;
      if (this.previewPending) {
        result = native.pollPreview();
        if (result === 1) {
          this.scheduleFrame();
          return;
        }
        this.previewPending = false;
        result = result === 0 ? native.present() : native.rebuild();
      } else {
        result = native.rebuild();
      }
      if (result !== 0) this.status = '无法更新画布';
    }, 16);
  }

  private edit(command: string, params: string): boolean {
    const reply = JSON.parse(native.execute(command, params, true)) as Reply;
    if (!reply.ok) {
      this.status = reply.error ?? '无法应用这次修改';
      return false;
    }
    this.status = '';
    this.refreshDocument();
    this.requestFrame();
    return true;
  }

  private selectLayer(id: number): void {
    const params: LayerParams = { layer: id };
    const reply = JSON.parse(native.execute('layer.select', JSON.stringify(params), false)) as Reply;
    if (reply.ok) {
      this.status = '';
      this.refreshDocument();
    } else {
      this.status = reply.error ?? '无法选择这个图层';
    }
  }

  private applyTransform(rotate: number, scaleX: number, scaleY: number): void {
    const params: TransformParams = { layer: this.activeLayer, rotate, scaleX, scaleY };
    this.edit('edit.transform', JSON.stringify(params));
  }

  private applyAdjustment(): void {
    const params: BrightnessParams = { brightness: this.brightnessValue, contrast: this.contrastValue };
    if (this.edit('image.adjustments.brightnessContrast', JSON.stringify(params))) {
      this.brightnessValue = 0;
      this.contrastValue = 0;
    }
  }

  private addText(): void {
    const text = this.caption.trim();
    if (!text) return;
    const view = JSON.parse(native.view()) as ViewReply;
    if (!view.ok || !view.result) return;
    const size = Math.max(12, Math.round(view.result.docWidth * 0.024));
    const params: TextParams = { x: size, y: size * 2, size, text };
    if (this.edit('type.create', JSON.stringify(params))) {
      this.caption = '';
      this.selectPanel(ToolPanel.None);
    }
  }

  private openGroup(panel: ToolPanel): void {
    if (panel === ToolPanel.Edit) this.editEntry = 1;
    if (panel === ToolPanel.Color) this.colorEntry = 0;
    this.selectPanel(panel);
  }

  private closePanel(): void {
    if (this.panel === ToolPanel.Text) {
      this.getUIContext().getFocusController().clearFocus();
    }
    this.panel = ToolPanel.None;
    this.status = '';
  }

  private selectPanel(panel: ToolPanel): void {
    if (this.panel === ToolPanel.Text && panel !== ToolPanel.Text) {
      this.getUIContext().getFocusController().clearFocus();
    }
    this.panel = panel;
    this.status = '';
  }

  private leaveEditor(): void {
    this.selectPanel(ToolPanel.None);
    this.editing = false;
  }

  @Builder
  private Library() {
    Column({ space: 14 }) {
      Column({ space: 4 }) {
        Text('图库').fontSize(32).fontWeight(FontWeight.Bold).fontColor(INK)
        Text('照片，随时开始编辑').fontSize(13).fontColor(MUTED)
      }.alignItems(HorizontalAlign.Start).width('100%')

      Row({ space: 12 }) {
        Text('+')
          .width(38).height(38).borderRadius(9)
          .backgroundColor(ACCENT).fontColor(Color.White)
          .fontSize(24).textAlign(TextAlign.Center)
        Column({ space: 3 }) {
          Text('导入照片或项目').fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK)
          Text('照片 · .pcraft · PSD · 相册').fontSize(11.5).fontColor(MUTED)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text('›').fontSize(22).fontColor(MUTED)
      }
      .width('100%').padding(14).borderRadius(12).backgroundColor(Color.White)
      .onClick(() => { if (!this.picking) this.choosePhoto(false); })

      if (this.hasPhoto) {
        Button('继续编辑', { type: ButtonType.Normal })
          .width('100%').height(44).borderRadius(10)
          .backgroundColor(INK).fontColor(Color.White).fontSize(14)
          .enabled(!this.picking)
          .onClick(() => { this.status = ''; this.editing = true; })
      }
      Button('从文件中选择', { type: ButtonType.Normal })
        .width('100%').height(44).borderRadius(10)
        .backgroundColor(Color.White).fontColor(INK).fontSize(14)
        .enabled(!this.picking)
        .onClick(() => { this.choosePhoto(true); })

      if (this.status) {
        Text(this.status).fontColor(DANGER).fontSize(13)
      }
    }
    .width('100%').constraintSize({ maxWidth: 420 }).padding(24)
    .backgroundColor(WARM)
  }

  @Builder
  private GroupButton(label: string, enabled: boolean, selected: boolean, action: () => void) {
    Button(label, { type: ButtonType.Normal })
      .height(52)
      .padding({ left: 10, right: 10 })
      .backgroundColor(Color.Transparent)
      .fontColor(selected ? ACCENT : SECONDARY)
      .fontSize(12.5)
      .fontWeight(selected ? FontWeight.Medium : FontWeight.Normal)
      .opacity(enabled ? 1 : 0.5)
      .onClick(() => { if (enabled) action(); })
  }

  @Builder
  private EntryText(label: string, selected: boolean, enabled: boolean, action: () => void) {
    Text(label)
      .fontSize(12)
      .fontColor(selected ? ACCENT : SECONDARY)
      .fontWeight(selected ? FontWeight.Medium : FontWeight.Normal)
      .opacity(enabled ? 1 : 0.5)
      .height(48)
      .padding({ left: 10, right: 10 })
      .onClick(() => { if (enabled) action(); })
  }

  @Builder
  private EditHead() {
    Row({ space: 4 }) {
      Button('✕', { type: ButtonType.Normal })
        .width(44).height(48).padding(0)
        .backgroundColor(Color.Transparent).fontColor(SECONDARY).fontSize(17)
        .onClick(() => { this.closePanel(); })
      if (this.panel === ToolPanel.Edit) {
        Scroll() {
          Row({ space: 2 }) {
            this.EntryText('裁剪', false, false, () => {})
            this.EntryText('旋转', true, true, () => {})
            this.EntryText('矫正', false, false, () => {})
            this.EntryText('透视', false, false, () => {})
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
      } else if (this.panel === ToolPanel.Color) {
        Scroll() {
          Row({ space: 2 }) {
            this.EntryText('光效', true, true, () => {})
            this.EntryText('色彩', false, false, () => {})
            this.EntryText('细节', false, false, () => {})
            this.EntryText('光线矫正', false, false, () => {})
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
      } else {
        Text(this.panel === ToolPanel.Layers ? '图层' : '文字')
          .fontSize(12).fontColor(SECONDARY).layoutWeight(1).textAlign(TextAlign.Center)
      }
      if (this.panel === ToolPanel.Color) {
        Button('✓', { type: ButtonType.Normal })
          .width(44).height(48).padding(0)
          .backgroundColor(Color.Transparent).fontColor(ACCENT).fontSize(17)
          .onClick(() => { this.applyAdjustment(); this.closePanel(); })
      } else if (this.panel === ToolPanel.Text) {
        Button('✓', { type: ButtonType.Normal })
          .width(44).height(48).padding(0)
          .backgroundColor(Color.Transparent).fontColor(ACCENT).fontSize(17)
          .enabled(this.caption.trim().length > 0)
          .opacity(this.caption.trim().length > 0 ? 1 : 0.5)
          .onClick(() => { this.addText(); })
      } else {
        Text('').width(44)
      }
    }
    .width('100%').height(52).padding({ left: 8, right: 8 })
    .backgroundColor(CHROME_BG)
    .border({ width: { top: 1 }, color: HAIRLINE })
  }

  @Builder
  private Inspector() {
    Column({ space: 12 }) {
      if (this.panel === ToolPanel.Layers) {
        Scroll() {
          Column({ space: 6 }) {
            ForEach(this.layers, (layer: Layer) => {
              Button(`${layer.name} · ${layer.kind}`, { type: ButtonType.Normal })
                .width('100%').height(40).borderRadius(8)
                .backgroundColor(layer.active ? '#2A1A10' : CONTROL_BG)
                .fontColor(layer.active ? ACCENT : LABEL).fontSize(13)
                .onClick(() => { this.selectLayer(layer.id); })
            }, (layer: Layer) => `${layer.id}:${layer.active}`)
          }.width('100%')
        }.constraintSize({ maxHeight: 220 })
      } else if (this.panel === ToolPanel.Edit) {
        Row({ space: 6 }) {
          this.TransformButton('左转 90°', () => { this.applyTransform(-90, 100, 100); })
          this.TransformButton('右转 90°', () => { this.applyTransform(90, 100, 100); })
        }.width('100%')
        Row({ space: 6 }) {
          this.TransformButton('水平翻转', () => { this.applyTransform(0, -100, 100); })
          this.TransformButton('垂直翻转', () => { this.applyTransform(0, 100, -100); })
        }.width('100%')
      } else if (this.panel === ToolPanel.Text) {
        TextInput({ text: this.caption, placeholder: '输入文字' })
          .height(40).borderRadius(8)
          .backgroundColor(CONTROL_BG).fontColor(LABEL)
          .placeholderColor(SECONDARY).caretColor(ACCENT)
          .enterKeyType(EnterKeyType.Done)
          .onSubmit(() => { this.addText(); })
          .onChange((text: string) => { this.caption = text; })
      } else if (this.panel === ToolPanel.Color) {
        Row() {
          Text('亮度').fontSize(13).fontColor(LABEL).layoutWeight(1)
          Text(`${this.brightnessValue}`).fontSize(12).fontColor(SECONDARY)
        }.width('100%')
        Slider({ value: this.brightnessValue, min: -100, max: 100 })
          .selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White)
          .onChange((value: number) => { this.brightnessValue = Math.round(value); })
        Row() {
          Text('对比度').fontSize(13).fontColor(LABEL).layoutWeight(1)
          Text(`${this.contrastValue}`).fontSize(12).fontColor(SECONDARY)
        }.width('100%')
        Slider({ value: this.contrastValue, min: -100, max: 100 })
          .selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White)
          .onChange((value: number) => { this.contrastValue = Math.round(value); })
      }
      if (this.status) {
        Text(this.status).fontColor('#FF9E8C').fontSize(12.5)
      }
    }
    .width('100%').constraintSize({ maxWidth: 560 })
    .padding({ left: 16, right: 16, top: 12, bottom: 14 })
    .borderRadius({ topLeft: 12, topRight: 12 })
    .backgroundColor(CHROME_BG)
    .border({ width: { top: 1 }, color: HAIRLINE })
    .margin({ bottom: this.panel === ToolPanel.Text ? Math.max(0, this.keyboardHeight - 48) : 0 })
  }

  @Builder
  private TransformButton(label: string, action: () => void) {
    Button(label, { type: ButtonType.Normal })
      .layoutWeight(1).height(40).borderRadius(8)
      .backgroundColor(CONTROL_BG).fontColor(LABEL).fontSize(12.5)
      .padding(0)
      .onClick(() => { action(); })
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Button('‹', { type: ButtonType.Normal })
          .width(36).height(36).borderRadius(18)
          .backgroundColor(Color.Transparent).fontColor(LABEL).fontSize(24)
          .padding(0)
          .onClick(() => { this.leaveEditor(); })
        Column({ space: 2 }) {
          Text('PhotoCraft').fontColor(LABEL).fontSize(16).fontWeight(FontWeight.Medium)
          Text(this.dimensions).fontColor(SECONDARY).fontSize(11.5)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button('↶', { type: ButtonType.Normal })
          .width(36).height(36).borderRadius(18)
          .backgroundColor(Color.Transparent).fontColor(LABEL).fontSize(18)
          .padding(0)
          .onClick(() => { this.edit('edit.undo', '{}'); })
        Button('↷', { type: ButtonType.Normal })
          .width(36).height(36).borderRadius(18)
          .backgroundColor(Color.Transparent).fontColor(LABEL).fontSize(18)
          .padding(0)
          .onClick(() => { this.edit('edit.redo', '{}'); })
        Button('图层', { type: ButtonType.Normal })
          .height(34).padding({ left: 10, right: 10 }).borderRadius(7)
          .backgroundColor(Color.Transparent).fontColor(LABEL).fontSize(12.5)
          .onClick(() => { this.openGroup(ToolPanel.Layers); })
        Button('完成', { type: ButtonType.Normal })
          .height(34).padding({ left: 14, right: 14 }).borderRadius(7)
          .backgroundColor(ACCENT).fontColor(Color.White).fontSize(13)
          .onClick(() => { this.leaveEditor(); })
      }.width('100%').height(56).padding({ left: 8, right: 12 }).backgroundColor(CHROME_BG)
      .visibility(this.editing ? Visibility.Visible : Visibility.None)

      Stack({ alignContent: Alignment.Bottom }) {
        XComponent({ id: 'pcCanvas', type: 'surface', libraryname: 'entry' })
          .width('100%').height('100%')
        if (this.editing) {
          if (this.panel !== ToolPanel.None) {
            this.Inspector()
          } else if (this.status) {
            Text(this.status).fontColor('#FF9E8C').backgroundColor(CHROME_BG)
              .padding(8).borderRadius(8).margin({ bottom: 12 })
          }
        } else {
          Column() { this.Library() }.width('100%').height('100%')
            .justifyContent(FlexAlign.Center).backgroundColor(WARM)
        }
      }.width('100%').layoutWeight(1).backgroundColor(CANVAS_BG)

      if (this.panel !== ToolPanel.None) {
        this.EditHead()
      } else {
        Scroll() {
          Row({ space: 2 }) {
            this.GroupButton('滤镜', false, false, () => {})
            this.GroupButton('编辑', true, false, () => { this.openGroup(ToolPanel.Edit); })
            this.GroupButton('调色', true, false, () => { this.openGroup(ToolPanel.Color); })
            this.GroupButton('消除', false, false, () => {})
            this.GroupButton('文字', true, false, () => { this.openGroup(ToolPanel.Text); })
            this.GroupButton('贴纸', false, false, () => {})
            this.GroupButton('边框', false, false, () => {})
            this.GroupButton('涂鸦', false, false, () => {})
            this.GroupButton('马赛克', false, false, () => {})
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
        .width('100%').height(52).backgroundColor(CHROME_BG)
        .border({ width: { top: 1 }, color: HAIRLINE })
        .visibility(this.editing ? Visibility.Visible : Visibility.None)
      }
    }.width('100%').height('100%').backgroundColor(CHROME_BG)
  }
}
