import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import native from 'libentry.so';
import { FilterKind, FilterParam, FilterParamKind, FilterFamily, FILTER_FAMILIES, findFilter } from './FilterCatalog';
import { AdjField, AdjGroup, AdjOneShot, AdjPreset, DetailKind, DetailShape,
  LIGHT_GROUPS, COLOR_GROUPS, LIGHT_FIXES, QUICK_CORRECTIONS, DETAIL_KINDS,
  findGroup, findDetail } from './AdjustCatalog';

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

interface HistoryResult {
  labels: string[];
  current: number;
}

interface HistoryReply {
  ok: boolean;
  result?: HistoryResult;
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

interface LayerCreateResult {
  layer: number;
}

interface LayerCreateReply {
  ok: boolean;
  result?: LayerCreateResult;
}

function findPreset(kind: DetailKind, title: string): AdjPreset | undefined {
  for (const p of kind.presets) { if (p.title === title) return p; }
  return undefined;
}

interface LayerParams {
  layer: number;
}

interface HistoryParams {
  state: number;
}

interface SelectRectParams {
  x: number;
  y: number;
  width: number;
  height: number;
  feather?: number;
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

// Primary tool rail, matching EditorGroup.allCases in the shared SwiftUI host.
enum ToolPanel {
  None,
  Layers,
  Filter,
  Edit,
  Selection,
  Color,
  Remove,
  Text,
  Sticker,
  Frame,
  Doodle,
  Mosaic,
  History
}

interface DockGroup {
  id: ToolPanel;
  label: string;
  glyph: string;
  enabled: boolean;
}

const DOCK: DockGroup[] = [
  { id: ToolPanel.Filter, label: '滤镜', glyph: '◎', enabled: true },
  { id: ToolPanel.Edit, label: '编辑', glyph: '⤢', enabled: true },
  { id: ToolPanel.Selection, label: '选区', glyph: '▧', enabled: true },
  { id: ToolPanel.Color, label: '调色', glyph: '◐', enabled: true },
  { id: ToolPanel.Remove, label: '消除', glyph: '⌫', enabled: true },
  { id: ToolPanel.Text, label: '文字', glyph: 'A', enabled: true },
  { id: ToolPanel.Sticker, label: '贴纸', glyph: '☺', enabled: false },
  { id: ToolPanel.Frame, label: '边框', glyph: '▣', enabled: false },
  { id: ToolPanel.Doodle, label: '涂鸦', glyph: '✎', enabled: false },
  { id: ToolPanel.Mosaic, label: '马赛克', glyph: '▦', enabled: true },
]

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
  // 调色 state: values keyed by "group.key", layer ids keyed by group.
  @State adjValues: Record<string, number> = {};
  @State adjLayers: Record<string, number> = {};
  @State adjField: string = 'bc.brightness';
  @State detailId: string = 'invert';
  @State detailKind: DetailKind = DETAIL_KINDS[0];
  @State detailPreset: Record<string, string> = {};
  @State adjStatus: string = '调整图层会建在当前图层上方';
  @State editEntry: number = 1;
  @State colorEntry: number = 0;
  @State keyboardHeight: number = 0;
  // Smart filter library state.
  @State filterFamily: number = 0;
  @State appliedFilter: string = '';
  @State selectedFilter: string = '';
  @State filterValues: Record<string, number> = {};
  @State filterOptions: Record<string, number> = {};
  @State filterToggles: Record<string, boolean> = {};
  @State dragKey: string = '';
  // Selection state for content-aware fill.
  @State hasSelection: boolean = false;
  @State selX: number = 100;
  @State selY: number = 100;
  @State selW: number = 200;
  @State selH: number = 200;
  @State selFeather: number = 0;
  // History state.
  @State historyLabels: string[] = [];
  @State historyCurrent: number = 0;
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
    this.previousKeyboardMode = uiContext.getKeyboardAvoidMode();
    uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.NONE);
    this.editorWindow.on('keyboardHeightChange', this.onKeyboardHeightChange);
    this.dragKey = this.newDragKey();
  }

  aboutToDisappear(): void {
    this.editorWindow?.off('keyboardHeightChange', this.onKeyboardHeightChange);
    this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
    if (this.frameTimer !== -1) clearTimeout(this.frameTimer);
    this.frameTimer = -1;
    this.previewPending = false;
  }

  private newDragKey(): string {
    return `filter.drag:${Date.now()}:${Math.floor(Math.random() * 100000)}`;
  }

  onBackPress(): boolean {
    if (this.panel !== ToolPanel.None) {
      this.closePanel();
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
      this.resetToolState();
      this.refreshDocument();
      this.requestFrame();
    } catch (_) {
      this.status = '无法打开相册或读取所选文件';
    } finally {
      this.picking = false;
    }
  }

  private resetToolState(): void {
    this.appliedFilter = '';
    this.selectedFilter = '';
    this.filterValues = {};
    this.filterOptions = {};
    this.filterToggles = {};
    this.filterFamily = 0;
    this.hasSelection = false;
    this.dragKey = this.newDragKey();
    this.adjValues = {};
    this.adjLayers = {};
    this.adjField = 'bc.brightness';
    this.detailId = 'invert';
    this.detailKind = DETAIL_KINDS[0];
    this.detailPreset = {};
    this.adjStatus = '调整图层会建在当前图层上方';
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
    this.refreshHistory();
  }

  private refreshHistory(): void {
    try {
      const reply = JSON.parse(native.history()) as HistoryReply;
      if (reply.ok && reply.result) {
        this.historyLabels = reply.result.labels;
        this.historyCurrent = reply.result.current;
      }
    } catch (_) {
      this.historyLabels = [];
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

  private exec(command: string, params: string, keepFrame: boolean = false): Reply {
    const reply = JSON.parse(native.execute(command, params, keepFrame)) as Reply;
    if (!reply.ok) this.status = this.humanError(reply.error);
    else this.status = '';
    return reply;
  }

  // The engine's refusal carries a `command \`id\` is not available right now: `
  // wrapper written for automation. The panel shows the reason only.
  private humanError(error?: string): string {
    if (!error) return '无法应用这次修改';
    const marker = 'is not available right now: ';
    const at = error.indexOf(marker);
    const text = at >= 0 ? error.slice(at + marker.length) : error;
    // The engine names the layer kind in English; say what the user can do.
    if (text.includes('not a pixel layer')) return '请选择一个像素图层';
    if (text.includes('no active layer')) return '请先选择一个图层';
    if (text.includes('no document open')) return '请先打开一张照片';
    return text;
  }

  private edit(command: string, params: string): boolean {
    const reply = this.exec(command, params, false);
    if (reply.ok) {
      this.refreshDocument();
      this.requestFrame();
    }
    return reply.ok;
  }

  private selectLayer(id: number): void {
    const params: LayerParams = { layer: id };
    const reply = this.exec('layer.select', JSON.stringify(params), false);
    if (reply.ok) this.refreshDocument();
  }

  private applyTransform(rotate: number, scaleX: number, scaleY: number): void {
    const params: TransformParams = { layer: this.activeLayer, rotate, scaleX, scaleY };
    this.edit('edit.transform', JSON.stringify(params));
  }

  // ---- 调色: grouped adjustment layers + one-shot commands ----

  private adjValue(group: string, f: AdjField): number {
    const k = `${group}.${f.key}`;
    const v = this.adjValues[k];
    return v === undefined ? f.initial : v;
  }

  private setAdjValue(group: string, f: AdjField, value: number): void {
    this.adjValues[`${group}.${f.key}`] = value;
  }

  private formatAdj(f: AdjField, value: number): string {
    return f.decimals === 0 ? `${Math.round(value)}` : value.toFixed(f.decimals);
  }

  /// Merge a params object with extra fields. `params` is a JSON object string
  /// (possibly "{}"); avoid a dangling comma when it is empty.
  private mergedBody(params: string, extra: string): string {
    const inner = params.slice(1, params.length - 1).trim();
    return inner.length > 0 ? `{${inner},${extra}}` : `{${extra}}`;
  }

  private createBody(params: string, name: string, coalesce: string): string {
    return this.mergedBody(params, `"name":"${name}","coalesce":"${coalesce}"`);
  }

  private setBody(params: string, layer: number, coalesce: string): string {
    return this.mergedBody(params, `"layer":${layer},"coalesce":"${coalesce}"`);
  }

  /// Build the raw-JSON fragment object for a group's current values.
  private adjParams(group: AdjGroup): string {
    const parts: string[] = [];
    for (const f of group.fields) {
      parts.push(`"${f.key}":${this.formatAdj(f, this.adjValue(group.id, f))}`);
    }
    // 色温/色调 uses Color Balance's midtone triplet (cyan-red, magenta-green,
    // yellow-blue); warmer temperature is a negative yellow-blue value.
    if (group.id === 'wb') {
      const t = this.adjValue('wb', group.fields[0]);
      const tint = this.adjValue('wb', group.fields[1]);
      parts.splice(0, parts.length);
      parts.push(`"midtones":[0,${Math.round(tint)},${Math.round(-t)}]`);
      parts.push('"preserveLuminosity":true');
    }
    return `{${parts.join(',')}}`;
  }

  private applyGroup(group: AdjGroup, coalesce: string): void {
    const layer = this.adjLayers[group.id];
    const params = this.adjParams(group);
    let command: string;
    let body: string;
    if (layer !== undefined) {
      command = 'layer.setAdjustment';
      body = this.setBody(params, layer, coalesce);
    } else {
      command = `layer.newAdjustmentLayer.${group.kind}`;
      body = this.createBody(params, group.title, coalesce);
    }
    const raw = native.execute(command, body, false) as string;
    const reply = JSON.parse(raw) as Reply;
    if (!reply.ok) {
      this.adjStatus = `${group.title}失败：${reply.error ?? '无回复'}`;
      return;
    }
    if (layer === undefined) {
      const root = JSON.parse(raw) as LayerCreateReply;
      const id = root.result?.layer;
      if (id !== undefined) this.adjLayers[group.id] = id;
    }
    this.adjStatus = `${group.title} · 图层 ${this.adjLayers[group.id] ?? '?'}`;
    this.refreshDocument();
    this.requestFrame();
  }

  private applyOneShot(item: AdjOneShot): void {
    if (this.edit(item.command, item.params)) {
      this.adjStatus = `已应用${item.title}`;
    } else {
      this.adjStatus = `${item.title}失败：请选择有像素的图层`;
    }
  }

  private detailParams(kind: DetailKind): string {
    const parts: string[] = [];
    if (kind.shape === DetailShape.Single || kind.shape === DetailShape.Channels ||
        kind.shape === DetailShape.Selective) {
      for (const f of kind.fields) {
        parts.push(`"${f.key}":${this.formatAdj(f, this.adjValue(kind.id, f))}`);
      }
    }
    if (kind.shape === DetailShape.Selective || kind.shape === DetailShape.Presets) {
      const chosen = this.detailPreset[kind.id];
      if (chosen !== undefined && chosen.length > 0) {
        const p = findPreset(kind, chosen);
        if (p !== undefined) {
          for (const k of Object.keys(p.params)) parts.push(`"${k}":${p.params[k]}`);
        }
      }
    }
    // Channel Mixer's monochrome grey row is four weights [r,g,b,constant].
    if (kind.id === 'channelMixer') {
      const r = Math.round(this.adjValue(kind.id, kind.fields[0]));
      const g = Math.round(this.adjValue(kind.id, kind.fields[1]));
      const b = Math.round(this.adjValue(kind.id, kind.fields[2]));
      parts.splice(0, parts.length);
      parts.push(`"gray":[${r},${g},${b},0]`);
      parts.push('"monochrome":true');
    }
    return `{${parts.join(',')}}`;
  }

  private applyDetail(kind: DetailKind, coalesce: string): void {
    const layer = this.adjLayers[kind.id];
    const params = this.detailParams(kind);
    let command: string;
    let body: string;
    if (layer !== undefined) {
      command = 'layer.setAdjustment';
      body = this.setBody(params, layer, coalesce);
    } else {
      command = `layer.newAdjustmentLayer.${kind.id}`;
      body = this.createBody(params, kind.title, coalesce);
    }
    const raw = native.execute(command, body, false) as string;
    const reply = JSON.parse(raw) as Reply;
    if (!reply.ok) {
      this.adjStatus = `${kind.title}失败：${reply.error ?? '无回复'}`;
      return;
    }
    if (layer === undefined) {
      const root = JSON.parse(raw) as LayerCreateReply;
      const id = root.result?.layer;
      if (id !== undefined) this.adjLayers[kind.id] = id;
    }
    this.adjStatus = `${kind.title} · 图层 ${this.adjLayers[kind.id] ?? '?'}`;
    this.refreshDocument();
    this.requestFrame();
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
      this.closePanel();
    }
  }

  private jumpHistory(index: number): void {
    const params: HistoryParams = { state: index };
    if (this.edit('history.selectState', JSON.stringify(params))) {
      this.hasSelection = false;
      this.appliedFilter = '';
      this.selectedFilter = '';
      this.status = `历史 · 第 ${index + 1} 步`;
    }
  }

  // ---- Smart filter library ----

  private paramNumber(key: string, p: FilterParam): number {
    const v = this.filterValues[`${this.selectedFilter}.${key}`];
    return v === undefined ? p.initial : v;
  }

  private paramOption(key: string, p: FilterParam): number {
    const v = this.filterOptions[`${this.selectedFilter}.${key}`];
    return v === undefined ? p.initial : v;
  }

  private paramToggle(key: string, p: FilterParam): boolean {
    const v = this.filterToggles[`${this.selectedFilter}.${key}`];
    return v === undefined ? p.initialBool : v;
  }

  private paramJSON(key: string, p: FilterParam): string {
    switch (p.kind) {
      case FilterParamKind.Slider: {
        const n = this.paramNumber(key, p);
        return p.decimals === 0 ? `${Math.round(n)}` : `${n.toFixed(p.decimals)}`;
      }
      case FilterParamKind.Options: {
        const i = Math.min(this.paramOption(key, p), p.options.length - 1);
        return `"${p.options[Math.max(0, i)]}"`;
      }
      case FilterParamKind.Toggle:
        return this.paramToggle(key, p) ? 'true' : 'false';
    }
  }

  private filterParamsJSON(kind: FilterKind): string {
    const parts: string[] = [];
    for (const p of kind.params) parts.push(`"${p.key}":${this.paramJSON(p.key, p)}`);
    return `{${parts.join(',')}}`;
  }

  private applyFilter(kind: FilterKind, replace: boolean): void {
    if (replace) {
      const del = this.exec('layer.smartFilter.delete', '{"index":0}', false);
      if (!del.ok) return;
      this.appliedFilter = '';
    }
    const needsAdd = this.appliedFilter === '';
    if (needsAdd) {
      // Best effort: an already-smart layer refuses the conversion, which is
      // exactly the state this needs. The filter command decides success.
      this.exec('filter.convertForSmartFilters', '{}', false);
      this.status = '';
    }
    const params = this.filterParamsJSON(kind);
    let cmd: string = kind.command;
    let payload: string = params;
    if (!needsAdd && kind.params.length > 0) {
      cmd = 'layer.smartFilter.setParams';
      payload = `{"index":0,"params":${params},"coalesce":"${this.dragKey}"}`;
    }
    const reply = this.exec(cmd, payload, false);
    if (reply.ok) {
      this.appliedFilter = kind.id;
      this.status = '';
      this.refreshDocument();
      this.requestFrame();
    }
  }

  private selectFilter(kind: FilterKind): void {
    this.selectedFilter = kind.id;
    this.dragKey = this.newDragKey();
    for (const p of kind.params) {
      if (p.kind === FilterParamKind.Slider) this.filterValues[`${kind.id}.${p.key}`] = p.initial;
      else if (p.kind === FilterParamKind.Options) this.filterOptions[`${kind.id}.${p.key}`] = p.initial;
      else this.filterToggles[`${kind.id}.${p.key}`] = p.initialBool;
    }
    const replace = this.appliedFilter !== '' && (this.appliedFilter !== kind.id || kind.params.length === 0);
    this.applyFilter(kind, replace);
  }

  private changeFilterParam(key: string, value: number): void {
    this.filterValues[`${this.selectedFilter}.${key}`] = value;
    const kind = findFilter(this.selectedFilter);
    if (kind && this.appliedFilter === this.selectedFilter) this.applyFilter(kind, false);
  }

  private applyCorrection(command: string, title: string, params: string = '{}'): void {
    // Success stays silent: the canvas is the confirmation.
    this.edit(command, params);
  }

  private applySelection(): void {
    const params: SelectRectParams = {
      x: Math.round(this.selX), y: Math.round(this.selY),
      width: Math.round(this.selW), height: Math.round(this.selH),
      feather: Math.round(this.selFeather)
    };
    if (this.edit('select.rect', JSON.stringify(params))) this.hasSelection = true;
  }

  private clearSelection(): void {
    if (this.edit('select.none', '{}')) this.hasSelection = false;
  }

  private applyContentAware(): void {
    if (!this.hasSelection) return;
    if (this.edit('edit.contentAwareFill', '{"sampling":"auto","output":"new"}')) {
      this.hasSelection = false;
    }
  }

  private openGroup(panel: ToolPanel): void {
    if (panel === ToolPanel.Edit) this.editEntry = 1;
    if (panel === ToolPanel.Color) {
      this.colorEntry = 0;
      this.adjField = 'bc.brightness';
    }
    if (panel === ToolPanel.Filter || panel === ToolPanel.Mosaic) {
      this.filterFamily = panel === ToolPanel.Mosaic ? 3 : 0;
      this.selectedFilter = '';
      this.appliedFilter = '';
      this.dragKey = this.newDragKey();
    }
    if (panel === ToolPanel.History) this.refreshHistory();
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

  // ---- Builders ----

  @Builder
  private DockTile(group: DockGroup) {
    Column({ space: 1 }) {
      Text(group.glyph)
        .fontSize(19)
        .fontColor(group.enabled ? (this.panel === group.id ? ACCENT : LABEL) : SECONDARY)
        .height(24)
        .textAlign(TextAlign.Center)
      Text(group.label)
        .fontSize(10.5)
        .fontColor(group.enabled ? (this.panel === group.id ? ACCENT : LABEL) : SECONDARY)
        .height(16)
        .textAlign(TextAlign.Center)
    }
    .width(50)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .opacity(group.enabled ? 1 : 0.5)
    .onClick(() => { if (group.enabled) this.openGroup(group.id); })
  }

  @Builder
  private IconButton(glyph: string, label: string, action: () => void, enabled: boolean = true) {
    Button(glyph, { type: ButtonType.Normal })
      .width(36).height(36).borderRadius(18).padding(0)
      .backgroundColor(Color.Transparent).fontColor(LABEL).fontSize(17)
      .opacity(enabled ? 1 : 0.4)
      .onClick(() => { if (enabled) action(); })
      .accessibilityText(label)
  }

  @Builder
  private PanelHead(title: string, done: boolean, onDone: () => void) {
    Row({ space: 4 }) {
      Button('✕', { type: ButtonType.Normal })
        .width(44).height(48).padding(0)
        .backgroundColor(Color.Transparent).fontColor(SECONDARY).fontSize(17)
        .onClick(() => { this.closePanel(); })
      Text(title).fontSize(13).fontColor(SECONDARY).layoutWeight(1).textAlign(TextAlign.Center)
      if (done) {
        Button('✓', { type: ButtonType.Normal })
          .width(44).height(48).padding(0)
          .backgroundColor(Color.Transparent).fontColor(ACCENT).fontSize(17)
          .onClick(onDone)
      } else {
        Text('').width(44)
      }
    }
    .width('100%').height(52).padding({ left: 8, right: 8 })
    .backgroundColor(CHROME_BG)
    .border({ width: { top: 1 }, color: HAIRLINE })
  }

  @Builder
  private FilterLibraryBody() {
    Column({ space: 6 }) {
      Scroll() {
        Row({ space: 2 }) {
          ForEach(FILTER_FAMILIES, (family: FilterFamily, i: number) => {
            Text(family.title)
              .fontSize(12)
              .fontColor(this.filterFamily === i ? ACCENT : SECONDARY)
              .height(32).padding({ left: 9, right: 9 })
              .onClick(() => { this.filterFamily = i; })
          }, (family: FilterFamily, i: number) => family.id)
        }
      }
      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')

      Scroll() {
        Column({ space: 8 }) {
          ForEach(FILTER_FAMILIES[this.filterFamily].filters, (kind: FilterKind) => {
            Column({ space: 4 }) {
              Button(kind.title, { type: ButtonType.Normal })
                .width('100%').height(38).borderRadius(8)
                .backgroundColor(this.selectedFilter === kind.id ? '#2A1A10' : CONTROL_BG)
                .fontColor(this.selectedFilter === kind.id ? ACCENT : LABEL).fontSize(12.5)
                .onClick(() => { this.selectFilter(kind); })
              if (this.selectedFilter === kind.id) {
                ForEach(kind.params, (p: FilterParam) => {
                  Column({ space: 2 }) {
                    if (p.kind === FilterParamKind.Slider) {
                      Row() {
                        Text(p.title).fontSize(11.5).fontColor(LABEL).layoutWeight(1)
                        Text(`${this.paramNumber(p.key, p).toFixed(p.decimals)}`)
                          .fontSize(11).fontColor(SECONDARY)
                      }.width('100%')
                      Slider({ value: this.paramNumber(p.key, p), min: p.min, max: p.max, step: p.step })
                        .selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White)
                        .width('100%')
                        .onChange((value: number) => { this.changeFilterParam(p.key, value); })
                    } else if (p.kind === FilterParamKind.Options) {
                      Text(p.title).fontSize(11.5).fontColor(LABEL).width('100%')
                      Scroll() {
                        Row({ space: 4 }) {
                          ForEach(p.options, (opt: string, oi: number) => {
                            Text(opt)
                              .fontSize(11)
                              .fontColor(this.paramOption(p.key, p) === oi ? ACCENT : SECONDARY)
                              .padding({ left: 8, right: 8 }).height(28)
                              .borderRadius(6)
                              .backgroundColor(this.paramOption(p.key, p) === oi ? '#2A1A10' : CONTROL_BG)
                              .onClick(() => {
                                this.filterOptions[`${kind.id}.${p.key}`] = oi;
                                const k = findFilter(this.selectedFilter);
                                if (k && this.appliedFilter === this.selectedFilter) this.applyFilter(k, false);
                              })
                          }, (opt: string, oi: number) => `${p.key}.${oi}`)
                        }
                      }
                      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
                    } else {
                      Row() {
                        Text(p.title).fontSize(11.5).fontColor(LABEL).layoutWeight(1)
                        Toggle({ type: ToggleType.Switch, isOn: this.paramToggle(p.key, p) })
                          .selectedColor(ACCENT)
                          .onChange((isOn: boolean) => {
                            this.filterToggles[`${kind.id}.${p.key}`] = isOn;
                            const k = findFilter(this.selectedFilter);
                            if (k && this.appliedFilter === this.selectedFilter) this.applyFilter(k, false);
                          })
                      }.width('100%')
                    }
                  }.width('100%')
                }, (p: FilterParam) => p.key)
              }
            }.width('100%')
          }, (kind: FilterKind) => kind.id)
        }.width('100%')
      }
      .scrollable(ScrollDirection.Vertical).width('100%').layoutWeight(1)
      if (this.status) {
        Text(this.status).fontColor('#FF9E8C').fontSize(11.5).width('100%')
      }
    }
    .width('100%').height('100%')
  }

  @Builder
  private SelectionBody() {
    Column({ space: 8 }) {
      Text('在文档坐标里拖出矩形选区，作为消除与局部调整的作用域。').fontSize(11.5).fontColor(SECONDARY)
      Column({ space: 2 }) {
        Row() { Text('X').fontSize(12).fontColor(LABEL).layoutWeight(1); Text(`${Math.round(this.selX)}`).fontSize(11).fontColor(SECONDARY) }.width('100%')
        Slider({ value: this.selX, min: 0, max: 1200, step: 1 }).selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White).width('100%')
          .onChange((v: number) => { this.selX = v; })
      }.width('100%')
      Column({ space: 2 }) {
        Row() { Text('Y').fontSize(12).fontColor(LABEL).layoutWeight(1); Text(`${Math.round(this.selY)}`).fontSize(11).fontColor(SECONDARY) }.width('100%')
        Slider({ value: this.selY, min: 0, max: 1200, step: 1 }).selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White).width('100%')
          .onChange((v: number) => { this.selY = v; })
      }.width('100%')
      Column({ space: 2 }) {
        Row() { Text('宽度').fontSize(12).fontColor(LABEL).layoutWeight(1); Text(`${Math.round(this.selW)}`).fontSize(11).fontColor(SECONDARY) }.width('100%')
        Slider({ value: this.selW, min: 1, max: 1200, step: 1 }).selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White).width('100%')
          .onChange((v: number) => { this.selW = v; })
      }.width('100%')
      Column({ space: 2 }) {
        Row() { Text('高度').fontSize(12).fontColor(LABEL).layoutWeight(1); Text(`${Math.round(this.selH)}`).fontSize(11).fontColor(SECONDARY) }.width('100%')
        Slider({ value: this.selH, min: 1, max: 1200, step: 1 }).selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White).width('100%')
          .onChange((v: number) => { this.selH = v; })
      }.width('100%')
      Column({ space: 2 }) {
        Row() { Text('羽化').fontSize(12).fontColor(LABEL).layoutWeight(1); Text(`${Math.round(this.selFeather)}`).fontSize(11).fontColor(SECONDARY) }.width('100%')
        Slider({ value: this.selFeather, min: 0, max: 100, step: 1 }).selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White).width('100%')
          .onChange((v: number) => { this.selFeather = v; })
      }.width('100%')
      Row({ space: 6 }) {
        Button('建立选区', { type: ButtonType.Normal }).layoutWeight(1).height(40).borderRadius(8)
          .backgroundColor(ACCENT).fontColor(Color.White).fontSize(12.5).onClick(() => { this.applySelection(); })
        Button('清除', { type: ButtonType.Normal }).layoutWeight(1).height(40).borderRadius(8)
          .backgroundColor(CONTROL_BG).fontColor(LABEL).fontSize(12.5).onClick(() => { this.clearSelection(); })
      }.width('100%')

      if (this.status) { Text(this.status).fontColor('#FF9E8C').fontSize(11.5) }
    }.width('100%')
  }

  private pixelCommandsEnabled(): boolean {
    const active = this.layers.find((layer: Layer) => layer.active);
    const kind = (active?.kind ?? '').toLowerCase();
    return kind === 'raster' || kind === 'pixel';
  }

  @Builder
  private RemoveBody() {
    Column({ space: 8 }) {
      Button('自动消除', { type: ButtonType.Normal })
        .width('100%').height(42).borderRadius(8)
        .backgroundColor(this.hasSelection ? ACCENT : CONTROL_BG)
        .fontColor(this.hasSelection ? Color.White : SECONDARY).fontSize(13)
        .enabled(this.hasSelection && this.pixelCommandsEnabled())
        .onClick(() => { this.applyContentAware(); })
      if (this.status) { Text(this.status).fontColor('#FF9E8C').fontSize(11.5) }
    }.width('100%')
  }

  @Builder
  private HistoryBody() {
    Column({ space: 4 }) {
      Text('点任意步骤跳转；未做新操作时，后面的步骤仍可前进。').fontSize(11).fontColor(SECONDARY).width('100%')
      Scroll() {
        Column({ space: 4 }) {
          ForEach(this.historyLabels, (label: string, index: number) => {
            Row({ space: 8 }) {
              Text(`${index + 1}`).fontSize(11).fontColor(index === this.historyCurrent ? ACCENT : SECONDARY).width(24)
              Text(label.length > 0 ? label : '未命名操作').fontSize(12.5).fontColor(LABEL).layoutWeight(1)
              if (index === this.historyCurrent) {
                Text('•').fontSize(16).fontColor(ACCENT).width(16)
              }
            }
            .width('100%').height(38).borderRadius(8).padding({ left: 10, right: 10 })
            .backgroundColor(index === this.historyCurrent ? '#2A1A10' : CONTROL_BG)
            .onClick(() => { if (index !== this.historyCurrent) this.jumpHistory(index); })
          }, (label: string, index: number) => `${index}.${label}`)
        }.width('100%')
      }.scrollable(ScrollDirection.Vertical).width('100%').layoutWeight(1)
      if (this.status) { Text(this.status).fontColor('#FF9E8C').fontSize(11.5) }
    }.width('100%').height('100%')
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
            this.EntryText('光效', this.colorEntry === 0, true, () => {
              this.colorEntry = 0; this.adjField = 'bc.brightness';
            })
            this.EntryText('色彩', this.colorEntry === 1, true, () => {
              this.colorEntry = 1; this.adjField = 'hsl.hue';
            })
            this.EntryText('细节', this.colorEntry === 2, true, () => { this.colorEntry = 2; })
            this.EntryText('光线矫正', this.colorEntry === 3, true, () => { this.colorEntry = 3; })
          }
        }
        .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
      } else {
        Text(this.panelTitle()).fontSize(12).fontColor(SECONDARY).layoutWeight(1).textAlign(TextAlign.Center)
      }
      if (this.panel === ToolPanel.Color || this.panel === ToolPanel.Text || this.panel === ToolPanel.Selection) {
        Button('✓', { type: ButtonType.Normal })
          .width(44).height(48).padding(0)
          .backgroundColor(Color.Transparent).fontColor(ACCENT).fontSize(17)
          .onClick(() => {
            if (this.panel === ToolPanel.Color) { this.closePanel(); }
            else if (this.panel === ToolPanel.Text) { this.addText(); }
            else if (this.panel === ToolPanel.Selection) { this.applySelection(); this.closePanel(); }
          })
      } else {
        Text('').width(44)
      }
    }
    .width('100%').height(52).padding({ left: 8, right: 8 })
    .backgroundColor(CHROME_BG)
    .border({ width: { top: 1 }, color: HAIRLINE })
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

  private panelTitle(): string {
    if (this.panel === ToolPanel.Layers) return '图层'
    if (this.panel === ToolPanel.Text) return '文字'
    if (this.panel === ToolPanel.Filter) return '智能滤镜库'
    if (this.panel === ToolPanel.Selection) return '选区'
    if (this.panel === ToolPanel.Remove) return '消除'
    if (this.panel === ToolPanel.History) return '历史'
    if (this.panel === ToolPanel.Mosaic) return '像素化'
    return ''
  }

  @Builder
  private Inspector() {
    Column({ space: 12 }) {
      this.EditHead()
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
        this.ColorBody()
      } else if (this.panel === ToolPanel.Filter || this.panel === ToolPanel.Mosaic) {
        this.FilterLibraryBody()
      } else if (this.panel === ToolPanel.Selection) {
        this.SelectionBody()
      } else if (this.panel === ToolPanel.Remove) {
        this.RemoveBody()
      } else if (this.panel === ToolPanel.History) {
        this.HistoryBody()
      }
      if (this.status && this.panel !== ToolPanel.Filter && this.panel !== ToolPanel.Mosaic
          && this.panel !== ToolPanel.Selection && this.panel !== ToolPanel.Remove
          && this.panel !== ToolPanel.History) {
        Text(this.status).fontColor('#FF9E8C').fontSize(12.5)
      }
    }
    .width('100%').constraintSize({ maxWidth: 560 })
    .padding({ left: 16, right: 16, top: 12, bottom: 14 })
    .borderRadius({ topLeft: 12, topRight: 12 })
    .backgroundColor(CHROME_BG)
    .border({ width: { top: 1 }, color: HAIRLINE })
    .margin({ bottom: this.panel === ToolPanel.Text ? Math.max(0, this.keyboardHeight - 48) : 0 })
    .constraintSize({ maxHeight: this.panel === ToolPanel.Filter || this.panel === ToolPanel.Mosaic || this.panel === ToolPanel.History ? 420 : 640 })
  }

  @Builder
  private FieldSlider(group: string, f: AdjField) {
    Column({ space: 4 }) {
      Row() {
        Text(f.title).fontSize(13).fontColor(LABEL).layoutWeight(1)
        Text(this.formatAdj(f, this.adjValue(group, f))).fontSize(12).fontColor(SECONDARY)
      }.width('100%')
      Slider({ value: this.adjValue(group, f), min: f.min, max: f.max, step: f.step })
        .selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White)
        .onChange((value: number) => {
          this.setAdjValue(group, f, value);
          const g = findGroup(group === 'bc' || group === 'exposure' ? LIGHT_GROUPS : COLOR_GROUPS, group);
          if (g !== undefined) this.applyGroup(g, `adj:${group}`);
        })
    }.width('100%')
  }

  @Builder
  private FieldStrip(groups: AdjGroup[]) {
    Scroll() {
      Row({ space: 2 }) {
        ForEach(groups, (g: AdjGroup) => {
          this.Tile(g.title, this.adjField.startsWith(g.id + '.'), true, () => {
            if (g.fields.length > 0) this.adjField = `${g.id}.${g.fields[0].key}`;
          })
        }, (g: AdjGroup) => g.id)
      }
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
  }

  @Builder
  private Tile(label: string, selected: boolean, enabled: boolean, action: () => void) {
    Button(label, { type: ButtonType.Normal })
      .fontSize(12).height(44).padding({ left: 10, right: 10 })
      .fontColor(selected ? ACCENT : (enabled ? LABEL : SECONDARY))
      .backgroundColor(selected ? '#2A1A10' : CONTROL_BG)
      .opacity(enabled ? 1 : 0.4)
      .onClick(() => { if (enabled) action(); })
  }

  @Builder
  private GroupFieldsBody(groups: AdjGroup[]) {
    Column({ space: 12 }) {
      this.FieldStrip(groups)
      ForEach(groups, (g: AdjGroup) => {
        if (this.adjField.startsWith(g.id + '.')) {
          ForEach(g.fields, (f: AdjField) => { this.FieldSlider(g.id, f) }, (f: AdjField) => f.key)
        }
      }, (g: AdjGroup) => g.id)
    }.width('100%')
  }

  @Builder
  private OneShotBody(items: AdjOneShot[]) {
    Column({ space: 8 }) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(items, (item: AdjOneShot) => {
          this.Tile(item.title, false, true, () => { this.applyOneShot(item); })
        }, (item: AdjOneShot) => item.command)
      }
      Text(this.adjStatus).fontSize(11).fontColor(SECONDARY)
    }.width('100%')
  }

  @Builder
  private DetailBody() {
    Column({ space: 10 }) {
      Scroll() {
        Row({ space: 2 }) {
          ForEach(DETAIL_KINDS, (d: DetailKind) => {
            Button(d.title, { type: ButtonType.Normal })
              .fontSize(12).height(44).padding({ left: 10, right: 10 })
              .fontColor(this.detailId === d.id ? ACCENT : LABEL)
              .backgroundColor(this.detailId === d.id ? '#2A1A10' : CONTROL_BG)
              .onClick(() => { this.detailId = d.id; this.detailKind = d; })
          }, (d: DetailKind) => d.id)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')

      if (this.detailKind.shape === DetailShape.OneShot) {
        Button(`应用${this.detailKind.title}`, { type: ButtonType.Normal }).fontSize(13).height(44).width('100%')
          .backgroundColor(ACCENT).fontColor(INK)
          .onClick(() => { this.applyDetail(this.detailKind, `adj.detail:${this.newDragKey()}`); })
      }
      if (this.detailKind.shape === DetailShape.Single ||
          this.detailKind.shape === DetailShape.Channels ||
          this.detailKind.shape === DetailShape.Selective) {
        ForEach(this.detailKind.fields, (f: AdjField) => {
          this.DetailFieldSlider(this.detailKind, f)
        }, (f: AdjField) => f.key)
      }
      if (this.detailKind.shape === DetailShape.Selective ||
          this.detailKind.shape === DetailShape.Presets) {
        this.PresetStrip(this.detailKind)
      }
      Text(this.adjStatus).fontSize(11).fontColor(SECONDARY)
    }.width('100%')
  }

  @Builder
  private DetailFieldSlider(kind: DetailKind, f: AdjField) {
    Column({ space: 4 }) {
      Row() {
        Text(f.title).fontSize(13).fontColor(LABEL).layoutWeight(1)
        Text(this.formatAdj(f, this.adjValue(kind.id, f))).fontSize(12).fontColor(SECONDARY)
      }.width('100%')
      Slider({ value: this.adjValue(kind.id, f), min: f.min, max: f.max, step: f.step })
        .selectedColor(ACCENT).trackColor('#2A2C31').blockColor(Color.White)
        .onChange((value: number) => {
          this.setAdjValue(kind.id, f, value);
          this.applyDetail(kind, `adj.detail:${kind.id}`);
        })
    }.width('100%')
  }

  @Builder
  private PresetStrip(kind: DetailKind) {
    Scroll() {
      Row({ space: 2 }) {
        ForEach(kind.presets, (p: AdjPreset) => {
          this.Tile(p.title, this.detailPreset[kind.id] === p.title, true, () => {
            this.detailPreset[kind.id] = p.title;
            this.applyDetail(kind, `adj.detail:${kind.id}:${p.title}`);
          })
        }, (p: AdjPreset) => p.title)
      }
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
  }

  @Builder
  private ColorBody() {
    Column({ space: 12 }) {
      if (this.colorEntry === 0) {
        this.GroupFieldsBody(LIGHT_GROUPS)
      } else if (this.colorEntry === 1) {
        this.GroupFieldsBody(COLOR_GROUPS)
      } else if (this.colorEntry === 2) {
        this.DetailBody()
      } else {
        this.OneShotBody(LIGHT_FIXES)
        Text('一次性校正').fontSize(12).fontColor(LABEL).margin({ top: 4 })
        this.OneShotBody(QUICK_CORRECTIONS)
      }
    }.width('100%')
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
      Row({ space: 4 }) {
        this.IconButton('‹', '返回图库', () => { this.leaveEditor(); })
        Column({ space: 2 }) {
          Text('PhotoCraft').fontColor(LABEL).fontSize(16).fontWeight(FontWeight.Medium)
          Text(this.dimensions).fontColor(SECONDARY).fontSize(11.5)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        this.IconButton('↶', '撤销', () => { this.edit('edit.undo', '{}'); })
        this.IconButton('↷', '重做', () => { this.edit('edit.redo', '{}'); })
        this.IconButton('▤', '图层', () => { this.selectPanel(ToolPanel.Layers); })
        this.IconButton('◷', '历史', () => { this.openGroup(ToolPanel.History); })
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

      if (this.panel === ToolPanel.None) {
        Scroll() {
          Row({ space: 2 }) {
            ForEach(DOCK, (group: DockGroup) => { this.DockTile(group) }, (group: DockGroup) => String(group.id))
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
