# 输入框与滑块的跨端一致性：其他框架怎么做，我们该怎么做

**状态：** 调研 + 决策建议（2026-12-12）
**范围：** CrossSwift 共享 SwiftUI 树在 iOS / Android / 鸿蒙上的 TextField、Slider 及派生控件
**结论先行：** 文本输入保留原生控件（这是唯一正确解），但把"外框/占位符/尺寸"收回到共享层；滑块改为共享自绘；禁用态、占位符、IME 三处按本文的常量与规则统一。

---

## 1. 问题是什么

同一份 SwiftUI 源码，在三个宿主上落到三种完全不同的控件实现：

| | iOS | Android | 鸿蒙 |
|---|---|---|---|
| 文本输入 | `UITextField`/`UITextView` | `BasicTextField`/`OutlinedTextField`（Compose） | `TextInput`（ArkUI） |
| 滑块 | `UISlider` | Compose `Slider`（Material） | ArkUI `Slider` |
| 高度 | 内容决定（约 20–36pt） | Material 触控目标 56dp | 40vp 默认 |
| 占位符 | `secondaryLabel` | 由主题 `onSurfaceVariant` 决定 | 主题色 |
| 光标/选择手柄 | 系统 | Compose 自绘 | 系统 |

三端"看起来不一样"不是 bug，是三个平台各自的设计语言。真正的问题是：**我们把"平台语言"和"产品语言"混在了一个控件里**——外框、留白、字号来自产品，光标、IME、选择来自平台，两边都没有对尺寸和颜色的最终决定权。

---

## 2. 其他框架的选择

### 2.1 React Native：原生控件，样式交给业务

- `TextInput` 是 host component：iOS 映射 `UITextField`/`UITextView`，Android 映射 `AppCompatEditText`；Fabric 之后挂载与布局同步，但文本状态仍是"原生先显示、JS 再回写"的受控模型。
- 框架不承诺三端一致：占位符颜色、下划线、内边距、键盘避让都要业务按平台写（`underlineColorAndroid`、`placeholderTextColor`、`KeyboardAvoidingView` 这些 API 的存在本身就是证据）。
- `Slider` 早已不在 core，社区包分别包 `UISlider` 与 `SeekBar`，外观完全跟随系统。

**代价：** 一致性靠人肉 if/else；**收益：** 输入法、选择、无障碍、触觉永远是系统级正确。

### 2.2 Compose Multiplatform：自绘，输入在追赶原生

- 除文本输入外全部 Skia 自绘，1.11 起并发渲染默认开启（渲染在独立线程），动画与列表性能接近原生。
- 文本输入长期是自绘：光标移动、选择手柄、上下文菜单（自动填充/翻译/查询）都比系统弱。1.11 才提供**实验性、基于 UIView 的原生输入**作为可选项——官方的说法是"想要最原生的手感就 opt-in"。
- 换言之：**连最坚定的自绘派，最后也把输入框交回给系统。**

### 2.3 Lynx（字节）：布局统一，控件原生

- 内置 `input` 元素在各端映射到原生输入控件（Android `AppCompatEditText`、iOS `UITextField`、鸿蒙 `TextInput`）。
- 自定义元素继承 `UIBase`，需要参与测量时实现 `ShadowNode.measure`；布局由 Lynx 引擎算，绘制交给原生。
- 因此 Lynx 的一致性是"布局一致"，不是"像素一致"。

### 2.4 Kuikly（腾讯）：分级——原子原生、高阶自实现、平台特效原生

- 两棵树：DSL 树直接映射成 Native 渲染树（没有虚拟 DOM 的第三棵），增删改指令驱动原生。
- 只有 `Text`、`Image`、`Input`、`ScrollView` 等极少数原子放原生；**约 60% 的高阶组件（List、Slider、Switch、DatePicker、Waterfall…）在 Kotlin 层重写**，做法是"照着原生实现原理再写一遍"。
- iOS 26 的液态玻璃 Slider/Switch 反过来在渲染层加平台专属组件，用 `enableGlassEffect(true)` 一个开关切过去。
- 布局用 Yoga（Flexbox），绘制原生。

**这就是和我们最接近的模型：控件按"原子性"分级，而不是按框架统一。**

### 2.5 对比

| 路线 | 代表 | 一致性 | 输入体验 | 性能 | 包体 |
|---|---|---|---|---|---|
| 全原生控件 | RN、Lynx | 低（布局一致，像素不一致） | 最好 | 最好 | 最小 |
| 全自绘 | CMP、Flutter | 最高 | 追赶原生（CMP 1.11 才补） | 好（独立渲染线程） | 较大 |
| 分级混合 | Kuikly、**CrossSwift** | 可控（共享层定产品语言） | 原生 | 好（只有原子跨桥） | 中 |

---

## 3. 我们的方案

CrossSwift 已经是分级模型：画布是原生 GPU 表面，控件是原生原子，其余是共享 SwiftUI 组合。要做的是把"分级线"画清楚，并且让共享层对**尺寸和颜色**有最终决定权。

### 3.1 控件契约（四原子 + 共享组合）

| 层 | 内容 | 谁负责 |
|---|---|---|
| 原子（原生） | 文本输入、滑块手势、开关、滚动 | 宿主：IME、选择、光标、无障碍、触觉 |
| 外框（共享） | 背景、圆角、描边、占位符、内边距 | 共享 SwiftUI：颜色与尺寸的唯一来源 |
| 组合（共享） | 参数行、瓦片、分类条、底栏、面板 | 共享 SwiftUI |
| 画布（原生） | 图像合成与显示 | 引擎 + 原生 surface |

规则：

1. 原子只画"内容"（文字 + 光标；轨道 + 拇指），不画产品外框。
2. 原子必须服从共享布局给出的 frame；宿主不得用平台最小触控高度把 frame 顶出去（Android 的 56dp、鸿蒙的 40vp 都是这一类）。
3. 平台最小触控目标用**透明命中区**补，不用可见外框补（Compose 可关掉 `minimumInteractiveComponentSize`，命中区由外层 `contentShape` 提供）。

### 3.2 文本输入

保留原生输入控件，理由是不可替代：IME 组合、光标、选择手柄、复制粘贴菜单、自动填充、无障碍朗读，自绘要各自实现一遍且永远落后一个系统版本。

统一三件事：

- **占位符**：用固定的 `secondaryLabel` 常量（深色 `#9A9AA0` / 浅色 `#6C6C72`），不要用"字段文字色 × 0.5"——叠乘后的实际对比度不可控（实测在深色面板上只有 1.1:1）。
- **高度**：默认样式统一 40pt（2026-12-12 决策）；`.plain` 由行数与字号决定，单行 32–36、两行 52–56。Android 的 Material 56dp 触底高度已改由共享布局给出，鸿蒙的 TextInput 填满共享 frame，iOS 用显式 `.frame(height: 40)` 钉住。不要再用平台最小触控目标顶大可见外框。
- **外框**：`.plain` 时只有容器底色，不加 Material 描边；默认样式才用平台外框（Material/iOS 各自语言），并且主题必须按**树里解析出的 colorScheme** 播种，不读系统设置。

### 3.3 滑块

两条路，**2026-12-12 决策：维持现状 (b)**——原生滑块 + 设计 token。理由：换自绘要重写无障碍语义与触觉反馈，收益（像素完全一致）小于代价；当前三端滑轨宽度、分合步、禁用态已对齐，剩余差异只是系统风味。保留下表供回溯。

| | (a) 共享自绘轨道 + 拇指 | (b) 原生滑块 + 设计 token |
|---|---|---|
| 像素一致 | 完全一致 | 只能近似（Material 拇指 20dp、iOS 28pt、ArkUI 胶囊） |
| 手势 | 共享 `DragGesture`，与画布手势同一套命中逻辑 | 平台各自处理 |
| 性能 | 一条 Canvas + 一次重绘，最轻 | 原生视图 + 重组 |
| 无障碍 | 需手写 `accessibilityValue`/`adjustable`（已具备） | 系统自带 |
| 触觉 | 需宿主提供 | 系统自带 |

> 原建议是产品面板走 (a)、系统设置走 (b)。用户 2026-12-12 拍板"滑块先这样"，因此当前实现全部是 (b)：共享布局给出满宽 frame，宿主继续用原生滑块。若日后要切 (a)，先把 `accessibilityValue`/`adjustable` 与触觉反馈一并补齐再切。

### 3.4 禁用态

禁用不是"消失"。`0.35 × #9E9E9E` 落在 `#101114` 上只有 1.7:1，实测效果是"这个按钮不存在"。规则：禁用态不低于 3:1（本次改为 0.55），并且仍然可被无障碍树读到（`accessibilityValue = "不可用"`）。

### 3.5 IME

三端统一为：**chrome 不动，底部 inset 增加，面板上移，画布缩小**。

- Android：targetSdk 36 强制 edge-to-edge，不加 `adjustResize` 时系统直接 pan 整个窗口，顶栏被推到状态栏下面（本次实测）。加了 `adjustResize` 后**不能再叠 `imePadding()`**，否则键盘高度被扣两次，面板只剩三分之一高；本次实测确认。
- iOS：SwiftUI 的键盘避让本来就是"缩可用高度"。
- 鸿蒙：ArkUI 默认避让模式同样是缩高度，不需要额外处理。

---

## 4. 性能

| 环节 | 现状 | 风险 |
|---|---|---|
| 树 → 快照 | 只发 `full`/`delta`/`noop`，节点按 key 缓存，默认值不编码 | 低 |
| 快照 → Compose | 每次 delta 都 `assembleList(rootOrder)` 全量装配一次 | 图层列表很长时是 O(n)；面板级别无感 |
| 拖动滑块 | 每次值变化都走一次快照 + 重组 | 低（节点少），但要避免整棵树重建 |
| 画布 | 原生 surface 直出，不经图片回传 | 低 |
| 鸿蒙 ArkTS | 递归构树，深树有栈溢出风险（runtime probe 有 jscrash 记录） | 中，深层列表要注意 |

测帧率的注意事项：本机 Android 模拟器是软件 GPU（`gfxinfo` 里 GPU 直方图出现 4950ms 桶），**不能用来评估真实帧率**；真机才有意义。iOS 无跨桥，鸿蒙只有 ArkTS 构树一层。

---

## 5. 决策记录（2026-12-12）

1. **滑块**：维持原生 (b)，不改共享自绘。已对齐满宽 frame、拖动合步与禁用态；剩余拇指/轨道/字体差异属系统风味。
2. **默认样式输入框**：统一压到 40pt。CrossSwift 共享布局把 Android/鸿蒙的 56dp 触底改为 40；Android 渲染器不再用 Material `OutlinedTextField`（它会按 56dp 内边距把 40pt 框里的字裁掉），改为自绘描边 + `BasicTextField`；iOS 侧图层重命名框显式 `.frame(height: 40)`。实测 Android/鸿蒙占位文字完整、高度一致。
3. **文字默认字号**：**不按各 OS 的系统字号**，维持共享显式字号与图层默认 72 文档像素。原因分两层：
   - UI 字号：共享树里所有 `Text` 都是显式 `.system(size: N)`，宿主按同一数值用各自字体渲染。若改成各 OS 的 `.body`（ iOS 17 / Android 16sp / 鸿蒙 16fp），工具坞瓦片会排不下——瓦片 `minWidth = 46pt`、标签 10pt 的"马赛克"三字占 30pt，换到 16pt 就占 48pt，超过最小宽度触发截断；脚位 9 项滤镜预设也会更拥挤。文字面板槽 340pt、现有内容约 200pt，单行放大 6pt 还够，但工具坞和脚位不够。
   - 图层字号：`type.create` 的 `size` 是**文档像素**，不是屏幕 pt/sp/fp。把 iOS 17 / Android 16 当文档像素填进 1600×1200 的图，字高只占画面 1%，基本看不见；而且三端会一样小，并没有换来一致。若要随文档变化，应该按短边比例（如 4.5%，1600×1200 → 54），但那会改变现有 72 的观感，本次不动。
4. **底栏脚位语义**：抽 `EditorFootModel` + `EditorFootMode.resolve`，把散在 9 个 `if showX` 分支里的 ✕/✓ 文案、中间行、启用条件收进一处；`EditorEditHead(model:)` 只消费模型。**图层面板与历史面板不并入该抽象**：它们分别是列表与回放，标题、高度、关闭语义都与"待提交编辑"不同，继续各管各的。

---

## 6. 响应式编辑器布局：右侧工具区的设计（2026-12-12）

用户看了像素蛋糕的录屏：桌面端是「顶栏 + 画布 + 右侧竖排工具图标 rail + 参数面板」两列，滑块与控件**拉通到面板宽度**。对照我们的三张截图，暴露四个问题：滑块/图层卡片没有拉通；工具坞永远在底部；图层/历史是右上角两个图标；iPad 大屏底部布局没利用右侧空间。

### 6.1 根因与已修

面板内容曾经被 `.editorPanel()` 里的 `.frame(maxWidth: 640)` 钉住。宽屏 bottom 面板比 640 宽时，右侧留出一条死槽，滑块轨道和图层卡片都只画到 640。**已去掉该上限**，内容填满宿主给的 slot——窄 trailing 栏里 340pt、宽 bottom 面板里满宽。三端构建 + 装机 + `workspace-layout-tests` 通过。

### 6.2 四个区，一次决策

真正的问题不是"面板能不能到右边"——`WorkspaceLayout` 在宽屏（宽 ≥ 832pt）早已把面板放右侧。问题是四个区各走各的：顶栏图标写死在 `EditorTopBar`、工具坞写死在 `mainContent` 的 VStack 末尾、面板位置由 `WorkspaceLayout` 单独决定。要响应式，就把它们收进**一个纯函数 `EditorChrome.resolve(size) -> 四个 rect`**：

| 区 | 内容 | 来源 |
|---|---|---|
| `nav` | 返回 / 标题 / 撤销重做 / 图层 / 历史 / 完成 | 现有 `EditorTopBar` |
| `rail` | 一级工具坞 10 项（滤镜…马赛克） | 现有 `EditorDock` / `EditorToolBar` |
| `canvas` | 原生 GPU surface + 手势叠加层 | 现有 `AdaptiveWorkspace` canvas |
| `panel` | 参数 / 图层 / 历史 / 文字 | 现有 inspector slot |

档位只由**窗口尺寸**决定，不读设备型号、不读平台：

| 档 | 条件（工作区尺寸） | nav | rail | panel |
|---|---|---|---|---|
| compact | 宽 < 832 且高 ≥ 400 | 顶栏（含图层/历史） | 底部横排 | 底部抽屉 |
| wide | 宽 ≥ 832，高 ≥ 320 | 顶栏（含图层/历史） | 底部横排 | 右侧 340pt 栏 |
| expanded | 宽 ≥ 1024 且高 ≥ 600 | 顶栏精简 | **右侧竖排 rail** | 右侧 rail 左边一列 |
| overlay | 高 < 320 | — | — | 覆盖画布 |

`GeometryReader` 拿尺寸 → resolve 出四 rect → 每个区按 rect 摆放并复用同一份视图（改 frame 不改身份，原生 surface 与草稿都在挂载状态，这正是 `AdaptiveWorkspace` 现在的原则）。**这样 `mainContent` 里不再有"是编辑态就显示操作头、否则显示工具坞"之外的位置判断，横竖屏切换只是 rect 变化。**

### 6.3 图层 / 历史改 dropdown

`Menu` 三端都有原生落点：iOS 原生 menu、Android `DropdownMenu`（`RenderDualStyleMenu`）、鸿蒙 `bindMenu`（`CrossSwiftUIHost.ets` 的 `kind === 'menu'`）。所以把右上角两个图标收成一个「更多」dropdown 技术上成立。但有一个产品取舍：图层和历史是**高频、需要看状态**的入口（图层数、是否有历史），藏进菜单后要点两下且看不到状态。建议：

- **compact / wide**：保留图标（当前行为），它们是最短路径；
- **expanded**：rail 竖排时，图层和历史作为 rail 里的两项（像像素蛋糕右侧的「历史」「图层」图标），不需要 dropdown；
- 若确实要 dropdown，把它做成**溢出菜单**收纳低频项（贴纸/边框/涂鸦/马赛克这些未接引擎的），而不是收纳图层/历史。

### 6.4 三端能做到什么程度

| 能力 | iOS | Android Compose | 鸿蒙 ArkUI | 结论 |
|---|---|---|---|---|
| 尺寸驱动四区 rect | GeometryReader 原生 | 快照 frame + Compose Box/offset | 快照 frame + ArkUI Stack/offset | ✅ 三端一致，共享层算、宿主画 |
| rail 横排 ↔ 竖排 | 换 HStack/VStack | 快照 `scrollDirection` → `horizontalScroll`/`verticalScroll` | 快照 `scrollDirection` → `ScrollDirection` | ✅ 一个轴参数切换，无平台分支 |
| 面板 bottom ↔ trailing | 现成 | 现成 | 现成 | ✅ 已上线 |
| 图层/历史 dropdown | 原生 menu | `DropdownMenu` | `bindMenu` | ✅ 三端有原生落点 |
| 画布随 rect 缩放不卸载 | 原生 surface | `AndroidNativeSurface` token | XComponent surface | ✅ 现有机制即可 |
| 面板拖动改宽度 / 悬浮可移动 | — | 需宿主手势 + 布局协商 | 同 | ⚠️ 快照是单向布局协议，拖动 docking 要三端各写宿主手势，暂不做 |
| 像素级复刻像素蛋糕（毛玻璃、液态玻璃 rail） | 系统材质 | 需自绘近似 | 需自绘近似 | ⚠️ 只追契约一致，不追像素一致 |

### 6.5 落地顺序与现状

1. **拉通（已做，三端）**：去掉 `.editorPanel()` 的 `.frame(maxWidth: 640)` 上限，内容填满宿主给的 slot。三端构建 + 装机 + `workspace-layout-tests` 通过。
2. **expanded 四区模型（iOS 已实施并验证；Android/鸿蒙待推进）**：用户确认参考截图后拍板先做 iOS、验证满意再推三端。iOS 专属 `mobile/ios/Sources/EditorChromeLayout.swift` 用纯函数 `EditorChromeLayout(size:showsPanel:isEdit:)` 算出 canvas/panel/rail/foot 五个 rect，档位只由尺寸定：

   | 档 | 条件 | rail | panel |
   |---|---|---|---|
   | overlay | 高 < 400 | 底部横排，画布全屏覆盖 | 无 |
   | compact | 宽 < 832 | 底部 56pt 横排 | 底部抽屉（留 40pt 画布缝） |
   | wide | 宽 ≥ 832 | 底部 56pt 横排 | 右侧 340pt 栏 |
   | expanded | 宽 ≥ 1024 且高 ≥ 600 | **右侧 60pt 竖排 rail** | rail 左侧 340pt 栏 |

   `editorContent` 用 `GeometryReader` 消费这些 rect：画布只改 frame 不改身份。**布局形态（已实施并验证）**：底部档位（compact / wide）的底栏只放一样东西——没开面板时是 rail，开了面板就是面板本身（连 ✕/✓ 头一起占住底栏，关掉后面板退场、rail 回来）；expanded 的竖 rail 是栏不是条，与面板并列，两者同时站。面板连同控件整体贴面板底边向上排（向下靠拢），抽屉与侧栏读法一致；多图胶片条是画布列的 footer（`chrome.filmstrip`，宽 = canvas 宽），来源为图库照片（导入 / 相机 / 批量结果都进 `MobileLibrary`），点缩略图切当前编辑图。

   **统一（第三轮，已实施并验证）**：上一轮把「图层/历史」当外挂塞进 rail、并给 `AdjustPanel` 加了 iOS 专属 `stripAboveSlider`，于是长出三处不一致——① 点「选区」后历史面板不消失（`showHistory` 游离在 `selectInspector` 之外，面板体优先渲染它）；② 点「滤镜/编辑」切换没反应（`selectGroup` 只置位不清位，旧面板的 `cropMode` 仍优先）；③ 手机端 rail 里没有图层/历史（那是另一个 `VerticalToolRail` 才有的项）。收法三条：

   1. **一套 rail 条目**：`EditorRailItem`（`.group` / `.layers` / `.history`）+ 一个 `EditorToolRail(items:pinned:axis:)`；横排竖排只是 `axis` 参数，标识统一 `editor.tool.<id>`；图层/历史 `pinned` 在滚动区之外，手机上不会被十个工具组挤出屏幕。
   2. **一个入口**：`openPanel(_:)` 是唯一改面板状态的地方——先关旧面板（保留其成果：钳制框应用、滤镜/调色留成图层），再清空全部标志，最后开新的；`selectGroup` / `openLayersFromTopBar` 的散点写法收掉。`activeRailItem` 由标志派生一次，rail 高亮、头部、面板体都读它，三者不可能再各说各话。
   3. **一个面板骨架**：头永远跟着面板走（`showsEditHead`，历史除外），参数顺序全端一致（滑块在前、参数切换在后，`stripAboveSlider` 删除），垂直对齐也全端一致（底对齐，`panelAtBottom` 分支删除）。

   用例：`testExpandedRightRailOnLargeWindow`、`testExpandedFilmstripIsCanvasFooter`、`testCompactBottomRailOnSmallWindow`、新增 `testRailSwitchesPanelsWithoutKeepingTheLastOpen`（图层 → 历史 → 编辑 → 调色 → 选区，每步只允许一个面板在，直接盯住上面 ①② 类 bug），iPhone SE 与 iPad 均全绿；`workspace-layout-tests` 通过。

   **滤镜与切图（第四轮，已实施并验证）**：上一轮滤镜在 rail 上灰着（组里只有头部预设条、没有面板），切图每次都弹确认。现在补了共享 `FilterPanel`（一条 `pcFilterPresets` 预设条，选中即改同一个 Color Lookup 调整层），`EditorGroup.filter.isAvailable` 转 true，滤镜与其他组共用同一个面板槽 / ✕✓ 头 / 脚位；头部不再重复列预设，只报当前 look（否则同一个「暖阳」有两个可点目标）。切图确认改用「当前历史索引 ≠ 打开/保存时的索引」判定：干净文档直接切、有改动才问，胶片条与「打开…」「相册」「批量结果」共用这一条规则。用例 `testFilterPresetAppliesAndReverts`（重写）与新增 `testFilmstripSwitchesCleanDocumentWithoutAsking`。

3. **dropdown（本轮不做）**：方向已被「图层/历史进 rail」取代——rail 贯穿全高、空间够，图层/历史已是 rail trigger，dropdown 反而多一次点击。低频未接引擎项（贴纸/边框/涂鸦/马赛克）暂留 rail，等验证满意若嫌多再考虑原生 `Menu`「更多」收纳。
4. **拖动 docking（不做）**：快照协议是单向的，代价高、收益低。

> 四区模型刻意做成 iOS 专属文件，不进共享层——三端共用一份 `EditorChromeLayout` 需要 Android Compose / 鸿蒙 ArkUI 同步实现 rect 消费，那是验证满意后的第二步，不在本轮。图层/历史的语义仍独立于 `EditorFootModel`。

## 参考

- React Native `TextInput`（host component、受控/非受控）与社区 `@react-native-community/slider`
- Compose Multiplatform 1.11.0 发布说明（iOS 原生文本输入 experimental、并发渲染默认开启）
- Lynx 文档：Custom Element（UIBase / ShadowNode measure）
- Kuikly 架构：两棵树渲染、60% 高阶组件 Kotlin 重写、iOS 26 液态玻璃专属组件
