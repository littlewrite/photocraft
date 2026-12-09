// Smart-filter catalog for the Harmony host. Mirrors SmartFilterKind.families
// in mobile/Sources/PhotoCraftMobile/DesktopToolPanel.swift and editor-interaction.md 4.4.
// Every command here is verified by `mobile_all_builtin_filters_work_as_smart_filters`.

export enum FilterParamKind { Slider, Options, Toggle }

export interface FilterParam {
  key: string
  title: string
  kind: FilterParamKind
  min: number
  max: number
  step: number
  initial: number
  decimals: number
  options: string[]
  initialBool: boolean
}

export interface FilterKind {
  id: string
  title: string
  glyph: string
  command: string
  params: FilterParam[]
}

export interface FilterFamily {
  id: string
  title: string
  filters: FilterKind[]
}

export function slider(key: string, title: string, min: number, max: number,
  step: number, initial: number, decimals: number = 0): FilterParam {
  return { key: key, title: title, kind: FilterParamKind.Slider, min: min, max: max,
    step: step, initial: initial, decimals: decimals, options: [], initialBool: false }
}

export function options(key: string, title: string, opts: string[], initial: number = 0): FilterParam {
  return { key: key, title: title, kind: FilterParamKind.Options, min: 0, max: opts.length - 1,
    step: 1, initial: initial, decimals: 0, options: opts, initialBool: false }
}

export function toggle(key: string, title: string, initial: boolean = false): FilterParam {
  return { key: key, title: title, kind: FilterParamKind.Toggle, min: 0, max: 1,
    step: 1, initial: 0, decimals: 0, options: [], initialBool: initial }
}

export const FILTER_FAMILIES: FilterFamily[] = [
  { id: 'blur', title: '模糊', filters: [
    { id: 'gaussianBlur', title: '高斯模糊', glyph: '◉', command: 'filter.blur.gaussianBlur', params: [slider('radius', '半径', 0.1, 40, 0.1, 4, 1)] },
    { id: 'average', title: '平均', glyph: '●', command: 'filter.blur.average', params: [] },
    { id: 'blur', title: '模糊', glyph: '◌', command: 'filter.blur.blur', params: [] },
    { id: 'blurMore', title: '进一步模糊', glyph: '◍', command: 'filter.blur.blurMore', params: [] },
    { id: 'boxBlur', title: '方框模糊', glyph: '▢', command: 'filter.blur.boxBlur', params: [slider('radius', '半径', 1, 100, 1, 4)] },
    { id: 'motionBlur', title: '动感模糊', glyph: '≋', command: 'filter.blur.motionBlur', params: [slider('angle', '角度', -360, 360, 1, 0), slider('distance', '距离', 1, 100, 1, 10)] },
    { id: 'radialBlur', title: '径向模糊', glyph: '◎', command: 'filter.blur.radialBlur', params: [slider('amount', '强度', 1, 100, 1, 10), options('method', '方式', ['spin', 'zoom']), options('quality', '质量', ['draft', 'good', 'best'], 1), slider('centerX', '中心 X', 0, 1, 0.05, 0.5, 2), slider('centerY', '中心 Y', 0, 1, 0.05, 0.5, 2)] },
    { id: 'surfaceBlur', title: '表面模糊', glyph: '▤', command: 'filter.blur.surfaceBlur', params: [slider('radius', '半径', 1, 100, 1, 5), slider('threshold', '阈值', 2, 255, 1, 15)] },
  ] },
  { id: 'sharpen', title: '锐化', filters: [
    { id: 'sharpen', title: '锐化', glyph: '✦', command: 'filter.sharpen.sharpen', params: [] },
    { id: 'sharpenMore', title: '进一步锐化', glyph: '✧', command: 'filter.sharpen.sharpenMore', params: [] },
    { id: 'sharpenEdges', title: '锐化边缘', glyph: '▣', command: 'filter.sharpen.sharpenEdges', params: [] },
    { id: 'unsharpMask', title: 'USM 锐化', glyph: '✦', command: 'filter.sharpen.unsharpMask', params: [slider('amount', '强度', 1, 300, 1, 50), slider('radius', '半径', 0.1, 20, 0.1, 1, 1), slider('threshold', '阈值', 0, 255, 1, 0)] },
    { id: 'smartSharpen', title: '智能锐化', glyph: '✧', command: 'filter.sharpen.smartSharpen', params: [slider('amount', '强度', 1, 300, 1, 100), slider('radius', '半径', 0.1, 32, 0.1, 1, 1), slider('reduceNoise', '减少杂色', 0, 100, 1, 10)] },
  ] },
  { id: 'noise', title: '杂色', filters: [
    { id: 'despeckle', title: '去斑点', glyph: '∴', command: 'filter.noise.despeckle', params: [] },
    { id: 'addNoise', title: '添加杂色', glyph: '⁙', command: 'filter.noise.addNoise', params: [slider('amount', '强度', 1, 100, 0.5, 12.5, 1), options('distribution', '分布', ['uniform', 'gaussian']), toggle('monochromatic', '单色'), slider('seed', '种子', 0, 1000, 1, 0)] },
    { id: 'median', title: '中间值', glyph: '▥', command: 'filter.noise.median', params: [slider('radius', '半径', 1, 50, 1, 2)] },
    { id: 'dustAndScratches', title: '蒙尘与划痕', glyph: '✳', command: 'filter.noise.dustAndScratches', params: [slider('radius', '半径', 1, 50, 1, 2), slider('threshold', '阈值', 0, 255, 1, 10)] },
  ] },
  { id: 'pixelate', title: '像素化', filters: [
    { id: 'mosaic', title: '马赛克', glyph: '▦', command: 'filter.pixelate.mosaic', params: [slider('cellSize', '单元格', 2, 60, 1, 12)] },
  ] },
  { id: 'stylize', title: '风格化', filters: [
    { id: 'emboss', title: '浮雕', glyph: '◧', command: 'filter.stylize.emboss', params: [slider('angle', '角度', -180, 180, 1, 135), slider('height', '高度', 1, 50, 1, 3), slider('amount', '强度', 1, 300, 1, 100)] },
    { id: 'findEdges', title: '查找边缘', glyph: '▢', command: 'filter.stylize.findEdges', params: [] },
    { id: 'solarize', title: '曝光过度', glyph: '◐', command: 'filter.stylize.solarize', params: [] },
  ] },
  { id: 'distort', title: '扭曲', filters: [
    { id: 'twirl', title: '旋转扭曲', glyph: '↻', command: 'filter.distort.twirl', params: [slider('angle', '角度', -180, 180, 1, 40)] },
    { id: 'pinch', title: '挤压', glyph: '◊', command: 'filter.distort.pinch', params: [slider('amount', '强度', -100, 100, 1, 50)] },
    { id: 'spherize', title: '球面化', glyph: '◉', command: 'filter.distort.spherize', params: [slider('amount', '强度', -100, 100, 1, 50), options('mode', '模式', ['normal', 'horizontalOnly', 'verticalOnly'])] },
    { id: 'wave', title: '波浪', glyph: '∿', command: 'filter.distort.wave', params: [slider('generators', '发生器', 1, 20, 1, 3), slider('wavelengthMin', '波长最小', 1, 100, 1, 10), slider('wavelengthMax', '波长最大', 2, 200, 1, 80), slider('amplitudeMin', '振幅最小', 1, 50, 1, 5), slider('amplitudeMax', '振幅最大', 1, 100, 1, 20), options('type', '类型', ['sine', 'triangle', 'square']), options('undefinedAreas', '边缘', ['wrap', 'repeat'])] },
    { id: 'ripple', title: '波纹', glyph: '≋', command: 'filter.distort.ripple', params: [slider('amount', '强度', -999, 999, 10, 50), options('size', '大小', ['small', 'medium', 'large'], 1)] },
    { id: 'polarCoordinates', title: '极坐标', glyph: '⊕', command: 'filter.distort.polarCoordinates', params: [options('mode', '模式', ['rectangularToPolar', 'polarToRectangular'])] },
  ] },
  { id: 'other', title: '其它', filters: [
    { id: 'highPass', title: '高反差保留', glyph: '⌁', command: 'filter.other.highPass', params: [slider('radius', '半径', 0.1, 100, 0.1, 10, 1)] },
    { id: 'minimum', title: '最小值', glyph: '⊟', command: 'filter.other.minimum', params: [slider('radius', '半径', 0.2, 50, 0.2, 2, 1), options('preserve', '保留', ['squareness', 'roundness'])] },
    { id: 'maximum', title: '最大值', glyph: '⊞', command: 'filter.other.maximum', params: [slider('radius', '半径', 0.2, 50, 0.2, 2, 1), options('preserve', '保留', ['squareness', 'roundness'])] },
    { id: 'offset', title: '位移', glyph: '→', command: 'filter.other.offset', params: [slider('horizontal', '水平', -100, 100, 1, 4), slider('vertical', '垂直', -100, 100, 1, 4), options('undefinedAreas', '边缘', ['wrap', 'repeat', 'transparent'])] },
  ] },
]

export function findFilter(id: string): FilterKind | undefined {
  for (const family of FILTER_FAMILIES) {
    for (const filter of family.filters) {
      if (filter.id === id) return filter
    }
  }
  return undefined
}
