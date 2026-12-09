// Shared source of truth for 调色 on HarmonyOS, mirroring the SwiftUI
// AdjustPanel / DetailAdjustPanel. Every entry maps to a real engine command;
// nothing here fakes a result. Values are the engine's own keys and ranges.

export interface AdjField {
  key: string;
  title: string;
  min: number;
  max: number;
  initial: number;
  step: number;
  decimals: number;
}

export interface AdjGroup {
  id: string;          // coalesce group, e.g. "bc", "hsl", "vib", "wb"
  kind: string;        // engine create kind: layer.newAdjustmentLayer.<kind>
  title: string;
  fields: AdjField[];
}

export interface AdjOneShot {
  command: string;     // e.g. "image.autoTone"
  title: string;
  params: string;      // JSON object string, "{}" when none
}

export interface AdjPreset {
  title: string;
  params: Record<string, string>;  // raw JSON fragments, e.g. '"warm"'
}

export enum DetailShape {
  OneShot,
  Single,
  Channels,
  Selective,
  Presets
}

export interface DetailKind {
  id: string;          // engine kind: layer.newAdjustmentLayer.<id>
  title: string;
  shape: DetailShape;
  fields: AdjField[];  // Single/Channels/Selective sliders
  presets: AdjPreset[];
}

function field(key: string, title: string, min: number, max: number,
               initial: number, step: number, decimals: number): AdjField {
  return { key, title, min, max, initial, step, decimals };
}

function preset(title: string, params: Record<string, string>): AdjPreset {
  return { title, params };
}

// ---- 光效 / 色彩: grouped adjustment layers ----
// Mirrors AdjCategory.fields and AdjustPanel.groupParams. exposure is in
// tenths (range -20...20, step 0.1) as the engine expects.
export const LIGHT_GROUPS: AdjGroup[] = [
  { id: 'bc', kind: 'brightnessContrast', title: '亮度/对比度', fields: [
    field('brightness', '亮度', -150, 150, 0, 1, 0),
    field('contrast', '对比度', -50, 100, 0, 1, 0),
  ]},
  { id: 'exposure', kind: 'exposure', title: '曝光', fields: [
    field('exposure', '曝光', -20, 20, 0, 0.1, 1),
    field('offset', '补光', -0.5, 0.5, 0, 0.01, 2),
  ]},
];

export const COLOR_GROUPS: AdjGroup[] = [
  { id: 'hsl', kind: 'hueSaturation', title: '色相/饱和度', fields: [
    field('hue', '色相', -180, 180, 0, 1, 0),
    field('saturation', '饱和度', -100, 100, 0, 1, 0),
    field('lightness', '明度', -100, 100, 0, 1, 0),
  ]},
  { id: 'vib', kind: 'vibrance', title: '鲜艳度', fields: [
    field('vibrance', '鲜艳度', -100, 100, 0, 1, 0),
  ]},
  { id: 'wb', kind: 'colorBalance', title: '色温/色调', fields: [
    field('temperature', '色温', -100, 100, 0, 1, 0),
    field('tint', '色调', -100, 100, 0, 1, 0),
  ]},
];

// ---- 光线矫正: one-shot histogram commands ----
export const LIGHT_FIXES: AdjOneShot[] = [
  { command: 'image.autoTone', title: '自动色调', params: '{}' },
  { command: 'image.autoContrast', title: '自动对比度', params: '{}' },
  { command: 'image.autoColor', title: '自动颜色', params: '{}' },
];

// ---- 一次性校正: one-shot pixel commands ----
export const QUICK_CORRECTIONS: AdjOneShot[] = [
  { command: 'image.adjustments.desaturate', title: '去色', params: '{}' },
  { command: 'image.adjustments.equalize', title: '均衡', params: '{}' },
  { command: 'image.adjustments.shadowsHighlights', title: '阴影高光',
    params: '{"shadowAmount":80,"blackClip":0,"whiteClip":0}' },
  { command: 'image.adjustments.replaceColor', title: '替换颜色',
    params: '{"color":"#4d66cc","fuzziness":200,"hue":90,"saturation":30}' },
  { command: 'image.adjustments.matchColor', title: '匹配颜色',
    params: '{"neutralize":true,"intensity":50}' },
];

// ---- 细节: 11 editable adjustment layers ----
const SELECTIVE_RANGES: AdjPreset[] = [
  preset('红', { 'colors': '"reds"' }),
  preset('黄', { 'colors': '"yellows"' }),
  preset('绿', { 'colors': '"greens"' }),
  preset('青', { 'colors': '"cyans"' }),
  preset('蓝', { 'colors': '"blues"' }),
  preset('洋红', { 'colors': '"magentas"' }),
  preset('白', { 'colors': '"whites"' }),
  preset('中性', { 'colors': '"neutrals"' }),
  preset('黑', { 'colors': '"blacks"' }),
];

const SELECTIVE_CHANNELS: AdjField[] = [
  field('cyan', '青', -100, 100, 0, 1, 0),
  field('magenta', '洋红', -100, 100, 0, 1, 0),
  field('yellow', '黄', -100, 100, 0, 1, 0),
  field('black', '黑', -100, 100, 0, 1, 0),
];

const MIXER_CHANNELS: AdjField[] = [
  field('red', '红', -200, 200, 100, 1, 0),
  field('green', '绿', -200, 200, 0, 1, 0),
  field('blue', '蓝', -200, 200, 0, 1, 0),
];

const NO_PRESETS: AdjPreset[] = [];
const NO_FIELDS: AdjField[] = [];

export const DETAIL_KINDS: DetailKind[] = [
  { id: 'invert', title: '反相', shape: DetailShape.OneShot,
    fields: NO_FIELDS, presets: NO_PRESETS },
  { id: 'threshold', title: '阈值', shape: DetailShape.Single,
    fields: [field('level', '色阶', 1, 255, 128, 1, 0)], presets: NO_PRESETS },
  { id: 'posterize', title: '色调分离', shape: DetailShape.Single,
    fields: [field('levels', '色阶数', 2, 255, 4, 1, 0)], presets: NO_PRESETS },
  { id: 'blackWhite', title: '黑白', shape: DetailShape.Channels,
    fields: [
      field('reds', '红', -200, 300, 40, 1, 0),
      field('yellows', '黄', -200, 300, 60, 1, 0),
      field('greens', '绿', -200, 300, 40, 1, 0),
      field('cyans', '青', -200, 300, 60, 1, 0),
      field('blues', '蓝', -200, 300, 20, 1, 0),
      field('magentas', '洋红', -200, 300, 80, 1, 0),
    ], presets: NO_PRESETS },
  { id: 'selectiveColor', title: '可选颜色', shape: DetailShape.Selective,
    fields: SELECTIVE_CHANNELS, presets: SELECTIVE_RANGES },
  { id: 'channelMixer', title: '通道混合器', shape: DetailShape.Channels,
    fields: MIXER_CHANNELS, presets: NO_PRESETS },
  { id: 'photoFilter', title: '照片滤镜', shape: DetailShape.Presets,
    fields: NO_FIELDS, presets: [
      preset('原图', { 'density': '0' }),
      preset('暖色', { 'filter': '"warming85"', 'density': '25' }),
      preset('冷色', { 'filter': '"cooling80"', 'density': '25' }),
      preset('褐色', { 'filter': '"sepia"', 'density': '30' }),
    ] },
  { id: 'gradientMap', title: '渐变映射', shape: DetailShape.Presets,
    fields: NO_FIELDS, presets: [
      preset('黑白', { 'stops': '[[0,"#000000"],[1,"#ffffff"]]' }),
      preset('棕褐', { 'stops': '[[0,"#2b1a0e"],[1,"#e8c896"]]' }),
      preset('蓝调', { 'stops': '[[0,"#0a1a3a"],[1,"#9fc4e8"]]' }),
    ] },
  { id: 'colorLookup', title: '颜色查找', shape: DetailShape.Presets,
    fields: NO_FIELDS, presets: [
      preset('原图', { 'lut': '"none"' }),
      preset('暖阳', { 'lut': '"warm"' }),
      preset('冷调', { 'lut': '"cool"' }),
      preset('青橙', { 'lut': '"tealOrange"' }),
    ] },
  { id: 'levels', title: '色阶', shape: DetailShape.Presets,
    fields: NO_FIELDS, presets: [
      preset('原图', {}),
      preset('提亮', { 'gamma': '1.4' }),
      preset('压暗', { 'gamma': '0.7' }),
      preset('增对比', { 'inBlack': '30', 'inWhite': '225' }),
    ] },
  { id: 'curves', title: '曲线', shape: DetailShape.Presets,
    fields: NO_FIELDS, presets: [
      preset('原图', {}),
      preset('S 曲线', { 'points': '[[0,0],[64,48],[192,208],[255,255]]' }),
      preset('提亮', { 'points': '[[0,0],[128,176],[255,255]]' }),
      preset('压暗', { 'points': '[[0,0],[128,80],[255,255]]' }),
    ] },
];

export function findGroup(groups: AdjGroup[], id: string): AdjGroup | undefined {
  for (const g of groups) { if (g.id === id) return g; }
  return undefined;
}

export function findDetail(id: string): DetailKind | undefined {
  for (const d of DETAIL_KINDS) { if (d.id === id) return d; }
  return undefined;
}
