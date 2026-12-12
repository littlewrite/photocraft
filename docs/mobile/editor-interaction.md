# 移动端编辑器交互契约

**状态：** v0 草案，等待确认
**范围：** 第一阶段只做 iOS（共享 SwiftUI）。Android、鸿蒙在本文件进入 Phase 2 前不改。
**基准：** [v4.4 产品原型](prototypes/product/interaction-spec.md)；与旧聊天或旧设计冲突时，以本文件为准。

这份文件是当前交互收敛的唯一锚点。任何改动先对应到下面的章节；没写进来的行为不做，需要新增先补文档。

## 0. 工作约定

1. 一次只开一个阶段；Phase 1 期间不动 Android/Harmony 的实现和 CrossSwift。
2. 每个交互改动在提交说明里引用章节号，并更新文末的变更记录。
3. 验收必须有证据：固定模拟器（iPhone SE、iPad）截图 + UI 用例；不接受“看着差不多”。
4. 需要拍板的点写进“待定决策”，不自行假设。

## 1. 从参考产品学到的机制

参考录屏：美图秀秀、像素蛋糕（编辑器与联机拍摄）。

- **三层坞**：一级工具条（图标+短标签，横向滚动）→ 二级分类（纯文字，选中为橙色）→ 三级参数面（滑块、开关、预设缩略图）。
- **进入即接管底部**：点工具后工具坞收起，参数面直接坐在底部操作头上；操作头最左是 ✕、最右是 ✓，都是无底色图标按钮。
- **画布永远不动**：参数面覆盖在画布上，脚位固定 56pt；打开/关闭工具、拖动滑块、切换分类都不改画布 bounds，原生画面不重设尺寸。
- **一次一个工具**：工具坞在会话期间不可用，先 ✕ 或 ✓ 退出再换工具；✕ 放弃本会话（回到打开面板时的历史位置），✓ 保留（可撤销）。
- **参数面内部滚动**，高度有上限，常用参数优先露出；预设是横向缩略图或 2 行网格。
- **每个滑块带数值和单条还原**；工具级另有“还原”。
- **模式化手势**：裁切、液化、变形时画布手势变成对应操作，其余时候是平移缩放。
- **顶部固定**：返回、撤销/重做、主操作（保存/导出），联机拍摄另有连接状态和曝光条。

我们采用以上机制；不采用参考产品的品牌色、图标和文案。

## 2. 编辑器解剖

```
┌ 顶栏：返回  标题/尺寸    撤销 重做 历史   完成/导出 ┐
├ 画布：覆盖层（裁切框、AI 框、对比）                   │
│ 参数面（工具打开时覆盖在画布上；平铺，无标题/卡片/边框）│
└ 底栏（固定 56pt）：工具坞（空闲） 或 ✕ … 分类 … ✓（工具中）┘
```

- 一级工具条：最小触控 44pt，图标+标签，可横向滚动；空闲态显示。
- 二级分类：位于操作头中间（✕ 与 ✓ 之间），纯文字、可横向滚动，选中为橙色文字，不加底色或描边。图标、按钮一律无边框、无卡片。
- 参数面：与操作头同属底部区域，内容平铺在面板底色上；不显示工具名和“收起”文字，不画卡片边框。
- 二级分类一次只显示一组参数（例如调整的“光效、曝光、色彩、色温”），切换只在操作头那一条上进行。
- 画布：bounds 恒定（顶栏与底栏之间），参数面只覆盖不占位；裁切/移动模式下手势含义切换。
- 操作头：56pt 高；✕ 在最左（取消/关闭本会话），✓ 在最右（完成），中间放二级分类，没有分类时放一个读数（如裁切尺寸、图层数）。

## 3. 状态模型

```text
activeTool: none | adjust | crop | text | selection | layers | move | transform
subMode:    每个工具自己的枚举（默认值在工具定义里写死并测试）
panel:      hidden | visible（由 activeTool 推导，不单独存）
gesture:    panZoom | cropRect | moveLayer | selectionDraw
```

规则：

- 选择工具 → 工具坞收起，参数面 + 操作头出现；工具会话期间不能再点其他工具。
- 关闭：操作头 ✕ 放弃本会话（裁切取消、调整/变换回到打开前的历史位置、图层直接关闭）或 ✓ 完成（裁切应用、调整保留、变换应用草稿）。
- 再次点当前工具不再适用：✅ 入口已经随工具坞收起。
- 撤销只作用于文档编辑；面板开关、滚动位置不进历史。
- 应用自己的页面和面板一律在视图树内切换：不用 `.sheet`、`fullScreenCover` 或应用自绘的对话框；系统选择器、权限和保存确认才走 OS 面。状态模型三端一致。

## 4. 工具定义

| 分组 | 参数面内容 | 手势 | 主操作 | 备注 |
|---|---|---|---|---|
| 编辑 · 裁剪 | 比例条（原始/自由/1:1/3:4/4:3/9:16/16:9）；拖出的矩形带尺寸读数 | 拖出/拖动/四角缩放 | ✓ 应用裁切 / ✕ 取消 | 选比例后自动框出最大居中矩形，并锁定宽高比；范围限制在图像显示区内 |
| 编辑 · 旋转 | 左/右转 90°、水平/垂直翻转、缩放/旋转滑块（各带单条还原） | 平移缩放 | ✓ 应用 / ✕ 放弃本会话 | 失败原因必须显示 |
| 选区 · 智能 | AI 识别（人脸/姿态/躯干/人物）+ 结果行“设为选区”；人物蒙版单独成层 | 平移缩放 | ✓ 保留选区 / ✕ 清除选区 | 选区是**作用域**，不是参数：保留后画布显示“选区已启用 · 清除”chip，调色/滤镜等新建图层都以它为蒙版并保留它，直到手动清除（`keepSelection`） |
| 选区 · 矩形 / 套索 | 一句手势说明 + 羽化滑杆（0–100px，作用于下一次拖出的选区）；已有选区时给 反选/全选/羽化当前/清除选区 | 在画面上拖出矩形或圈出多边形（`selectionDraw`） | ✓ 保留选区 / ✕ 清除选区 | 拖拽松手即一次 `select.rect` / `select.lasso`；选区以虚线轮廓常驻画布（精确形状未知时退回 `document.inspect` 的 `selectionBounds` 矩形）；已有具体选区后不再显示 AI 检测框 |
| 滤镜 | 操作头中间换成 9 个预设（原图 + 8 个内置 LUT） | 平移缩放 | ✓ 应用滤镜 / ✕ 取消 | 预设 = 一个 Color Lookup 调整图层；切换预设改同一图层 |
| 调色 · 光效 | 单滑杆 + 图标条：亮度/对比度/曝光/补光；单条还原；有选区时条上方显示“作用于选区” | 平移缩放 | ✓ 完成 / ✕ 放弃本会话 | 参考同类产品的参数条：一次只显示一个滑块，面板高度恒定；选区归“选区”工具，调色不再自带局部 |
| 调色 · 色彩 | 单滑杆 + 图标条：色相/饱和度/明度/鲜艳度/色温/色调 | 平移缩放 | ✓ 完成 / ✕ 放弃本会话 | 同上；切换参数不改变面板高度 |
| 调色 · 光线矫正 | 三个一次性校正瓦片：自动色调/自动对比度/自动颜色（各是一步可撤销） | 平移缩放 | ✓ 完成 / ✕ 放弃本会话 | 对应桌面端 Image 菜单的 Auto Tone/Contrast/Color；作用于当前像素图层，失败原因写在面板内 |
| 文字 | 内嵌面板：多行输入、字号、5 个颜色、左/中/右对齐 | 平移缩放 | ✓ 添加文字 / ✕ 关闭 | 不再是系统抽屉；脚位不再写“输入文字后点 ✓”提示，✓ 置灰即表达未就绪；✓ 一次 `type.create` 成图层 |
| 图层（顶栏） | 图层列表、当前图层、可见性、属性与结构操作；选中后可“移动” | 平移缩放 | ✕ 关闭（脚位无 ✓） | 可见性用眼睛图标；选中 = 行底色 + 左侧橙条，不再加行尾勾；非列表页由“返回”回列表 |
| 移动（图层面板入口） | 无参数面；操作头给 ✕ 与提示 | 拖动图层 | ✕ 退出移动 | 拖动 = 整段手势一个撤销步 |
| 历史 | 历史行、跳转（iOS 用 sheet） | 平移缩放 | 关闭 | 与撤销/重做同一状态源 |

### 4.1 目标菜单结构（按产品清单）

一级工具条（空闲态，已落地）：滤镜、编辑、**选区**、调色、消除、文字、贴纸、边框、涂鸦、马赛克。
进入带子项的分组后，**同一行**换成该组子项（✕ 在最左、✓ 在最右），参数面在其上方。没有引擎路径的组与条目保持可见但灰显、不可点：

| 分组 | 子项 | 当前实现 |
|---|---|---|
| 编辑 | 裁剪、旋转、矫正、透视 | 裁剪（含 7 个比例预设）、旋转（变换里的旋转/翻转/缩放）、透视（`image.perspectiveCrop`，见 4.3）已接；矫正未接 |
| 选区 | 智能（人脸、姿态、躯干、人物）、矩形、套索 | 智能识别与“设为选区/用作选区/生成蒙版”、矩形/套索拖拽、羽化、反选/全选已接；画笔/橡皮选区未接 |
| 滤镜 | 原图、暖阳、冷调、青橙、漂白、褪色、夜戏、黑白、冲印；智能滤镜库 | 预设模式已接：进入即脚位显示 9 个 LUT 预设，✕ 回退到进入时的历史点、✓ 保留，切换预设改同一个 Color Lookup 调整层（不再叠层）；智能滤镜库经「消除」脚位的「滤镜库」进入（见 4.3/4.4） |
| 调色 | 光效、色彩、细节、光线矫正 | 光效（亮度/对比度/曝光/补光）、色彩（色相/饱和度/明度/鲜艳度/色温/色调）、光线矫正（自动色调/自动对比度/自动颜色）、细节（11 种桌面调整层，见 4.2）、一次性校正（去色/均衡/阴影高光/替换颜色/匹配颜色，见 4.5）已接 |
| 消除 | 基础、自动、修补 | 自动（内容识别填充 `edit.contentAwareFill`，需先有选区，见 4.3）已接；基础/修补未接 |
| 文字 | 文字输入与图层 | 已接（内嵌参数面） |
| 涂鸦 | 手动、一键 | 未接 |
| 马赛克 | — | 已接（一级组直达滤镜库的像素化族，见 4.4） |
| 贴纸 / 边框 / 涂鸦 | — | 未接（贴纸无引擎命令；边框是设计画板语义；涂鸦需画布涂抹手势，见 4.4） |

- 未接的项在行内显示为灰色不可点，不伪造结果；接入后按同一行位替换。
- 一级工具坞里凡已接的组必须可点并直达对应参数面：滤镜组进入 9 个 LUT 预设模式（对齐 iOS 基准），智能滤镜库经「消除」脚位的「滤镜库」进入，马赛克组直达滤镜库的像素化族。宿主按本端实际可用的功能传 `extraAvailable`；共享 Demo 已接入预设与智能滤镜库，因此这两组须显式放行（`extraAvailable: [.filter, .remove]`），不得灰显——否则与本节“滤镜已接”的契约冲突。
- `图层` 已在顶栏；脚位只给 ✕。
- `移动` 不作为 tab：选中图层后在图层面板里点“移动”，或后续改成画布直接拖动（待定）。
- `选区` 是一级工具（作用域），不并入调色；蒙版是图层的持久作用域，选区面板里的“生成蒙版”即把人物变成当前图层的蒙版；消除·自动未接。

### 4.2 调色·细节：桌面调整层

“细节”分类承载桌面 `Image › Adjustments` 里已有引擎实现、但此前移动端未接的 11 种调整层。每一种都是一个可再编辑、可撤销的调整图层，走 `layer.newAdjustmentLayer.<kind>` 创建、`layer.setAdjustment` 更新，与光效/色彩共用同一套共享逻辑：首次改动建层、一次拖动共用一个 coalesce 键、重置只改已有层、有选区时以选区为蒙版并保留它。按参数形态分三组，参数面沿用 `PanelTile` / `PanelSliderRow` / `PanelTab`，不另写样式：

| 组 | 调整层（kind） | 参数面 | 引擎参数 |
|---|---|---|---|
| 一键 | 反相 `invert` | 单个瓦片，点一次建一层 | `{}` |
| 单值 | 阈值 `threshold`、色调分离 `posterize` | 单滑杆 + 图标条 | `level` 1–255 / `levels` 2–255 |
| 多通道 | 黑白 `blackWhite`、可选颜色 `selectiveColor`、通道混合器 `channelMixer` | 通道行（每条一个滑杆 + 还原） | 见 `adjust_params.rs` / `adjust_cmds.rs` |
| 预设 | 照片滤镜 `photoFilter`、渐变映射 `gradientMap`、颜色查找 `colorLookup` | 预设瓦片（选一个建/改同一层） | `filter` / `lut` / `stops` |
| 曲线 | 色阶 `levels`、曲线 `curves` | 曲线/色阶编辑面（待定，见下） | `points` / 通道对象 |

未纳入调整层批次：`replaceColor`、`matchColor`、`hdrToning`、`desaturate`、`equalize`、`shadowsHighlights` —— 桌面这些要么有专门对话框、要么属于一次性校正。其中 `desaturate`/`equalize` 已在 4.3 作为一次性校正接入，`shadowsHighlights`/`replaceColor`/`matchColor` 在 4.5 补齐；`hdrToning` 因会扁平化整个图像且仅 16-bit/RGB 可用，不作为移动端一键项。它们都不是 `layer.newAdjustmentLayer.<kind>` 调整层，不显示为可点的调整层项，不伪造结果。

**待定决策（不自行假设）：** 色阶与曲线的桌面交互是可拖控制点/直方图编辑面，共享 SwiftUI 目前只有滑杆与瓦片两种原语。本批先把 `levels` / `curves` 作为“预设曲线”瓦片接入（原图 + 若干内置 S 曲线），完整控制点编辑面留到有专门控件设计时再做；这不改变它们创建的是真实、可再编辑的调整图层。

### 4.3 桌面功能第二批：智能滤镜 / 一次性校正 / 消除 / 透视

本批把桌面端四类已有引擎真实现、但移动端此前灰显的功能接入共享 SwiftUI。它们共用一个数据驱动的 `DesktopToolPanel`，按一级工具分类进入，仍是一次一个工具、✕ 放弃、✓ 完成、参数面只覆盖画布的既有规则。四类的历史语义不同，面板内按组分别写清，不混用。

| 一级工具 / 子项 | 引擎命令链 | 历史语义 | 参数面 |
|---|---|---|---|
| 滤镜 · 智能滤镜库（高斯模糊 / USM 锐化 / 马赛克 / 扭曲 / findEdges 等） | `filter.convertForSmartFilters` → `filter.<kind>` 加滤镜 → `layer.smartFilter.setParams` 改参数 | 首次进入把当前像素层转成智能对象；每个滤镜一层内可再编辑，改参数用 setParams 不叠加、一次拖动一个撤销步；关闭保留 | 滤镜瓦片 + 每个滤镜的滑杆（半径/强度/cellSize/角度等），沿用 `PanelTile`/`PanelSliderRow` |
| 调色 · 一次性校正（去色 / 均衡） | `image.adjustments.desaturate` / `image.adjustments.equalize` | 作用于当前像素层，点一次一步可撤销 | 一键瓦片，与光线矫正同构 |
| 消除 · 自动 | `edit.contentAwareFill {"sampling":"auto","output":"new"}` | 需先有选区；一步可撤销，输出到新层保留原图 | 一句手势说明 + “生成蒙版/选区”入口；无选区时显示原因、不伪造 |
| 编辑 · 透视 | `image.perspectiveCrop {"corners":[[x,y]×4],"width","height"}` | 四角拖出梯形 → 一步矫正为新画布 | 四角交互（在画面上拖点）+ 输出尺寸读数 |

**为什么不把智能滤镜做成 destructive 滤镜**：`filter.*` 直接改像素、coalesce 只合并历史不回退，连续拖动会把马赛克等效果逐次叠加（越拖越糊）。桌面端对这类滤镜的正解是智能滤镜——引擎 `filter.convertForSmartFilters` + `layer.smartFilter.setParams` 让参数从原始像素重算。本批据此走智能滤镜路径，不用 destructive 直改。

**未纳入本批**：消除的“基础/修补”（画笔式，需画布涂抹交互）、涂鸦、贴纸、边框，仍灰显；透视的完整四角手势若共享画布原语不足，先用固定的居中梯形预设接入真实 `image.perspectiveCrop`，完整拖角列为待定决策。

**待定决策（不自行假设）：** 智能滤镜的“滤镜栈”（增删/排序/显隐多个滤镜）桌面是专门面板；本批一次只保留一个智能滤镜（再次选滤镜用 setParams 改当前一个），滤镜栈管理另行排期。

### 4.4 桌面功能第三批：滤镜库扩至全部内置滤镜 + 马赛克入口

本批把智能滤镜库从 5 种扩到引擎全部 31 种真实现 `filter.*`，并把原灰显的“马赛克”一级组接到滤镜库的像素化族。仍走 4.3 已验证的智能滤镜路径（`convertForSmartFilters` → `filter.*` → `setParams`），不改历史语义。

| 位置 | 命令 | 历史/预览语义 | 参数面 |
|---|---|---|---|
| 滤镜 · 智能滤镜库（31 种） | 引擎 `filters.rs` 全部 `filter_cmd!`：模糊 8 / 锐化 5 / 杂色 4 / 像素化 1 / 风格化 3 / 扭曲 6 / 其它 4 | 与 4.3 相同：一层内一个可再编辑智能滤镜，改参数不叠加、一次拖动一个撤销步 | 数值参数用滑杆；枚举参数（`mode` / `size` / `distribution` / `quality` / `type` / `method` / `preserve` 等）用横向选项瓦片；布尔用开关 |
| 马赛克（一级组） | 进入后直达滤镜库的像素化族 | 同上 | 复用滤镜库参数面 |

**分族与数量**：模糊（高斯/平均/模糊/进一步模糊/方框/运动/径向/表面）、锐化（锐化/进一步/锐化边缘/USM/智能）、杂色（去斑点/添加杂色/中间值/蒙尘划痕）、像素化（马赛克）、风格化（浮雕/查找边缘/曝光过度）、扭曲（旋转扭曲/挤压/球面化/波浪/波纹/极坐标）、其它（高反差保留/最小值/最大值/位移）。

**为什么不接贴纸/边框/涂鸦/消除基础**：贴纸无引擎命令；`layer.frame.*` 是设计画板（x/y/width/height）而非照片边框装饰；涂鸦与消除基础/修补依赖 `paint.*` 画笔系统的连续笔画坐标流，共享 SwiftUI 目前无画布涂抹原语，需另立手势设计，列为待定决策。

**待定决策（不自行假设）：** 31 种滤镜以平铺瓦片按族分节展示，不做折叠层级（共享原语无 accordion）；完整四角拖角手势、画布涂抹画笔、滤镜栈管理仍另行排期。

### 4.5 桌面功能第四批：一次性校正补齐（阴影高光 / 替换颜色 / 匹配颜色）

本批把 4.3 只接了去色/均衡的“一次性校正”组补齐到桌面 `Image › Adjustments` 里可安全一键的另外三项。三项与去色/均衡同构：作用于当前像素层，点一次一步可撤销，走 `image.adjustments.*`，共用 4.3 的一次性校正瓦片与 `applyCorrection` 逻辑，不新增交互原语、不改历史语义。参数用引擎测试已验证的典型值，不做完整对话框（桌面这三项是专门对话框，完整参数面列为待定决策）。

| 子项 | 引擎命令与参数 | 历史语义 | 参数面 |
|---|---|---|---|
| 阴影/高光 | `image.adjustments.shadowsHighlights {"shadowAmount":80,"blackClip":0,"whiteClip":0}` | 当前像素层，一步可撤销，尊重选区 | 一键瓦片 |
| 替换颜色 | `image.adjustments.replaceColor {"color":"#4d66cc","fuzziness":200,"hue":90,"saturation":30}` | 同上 | 一键瓦片 |
| 匹配颜色 | `image.adjustments.matchColor {"neutralize":true,"intensity":50}` | 同上；无需第二个文档的中性化预设 | 一键瓦片 |

**为什么三项能一键、hdrToning 不能**：三项在 8-bit/RGB 的普通文档上以默认/典型参数就有可见效果，且一步可撤销（`adjust_cmds/tests.rs::destructive_adjustments_all_depths_and_modes_one_undo_step` 已覆盖），适合复用现有瓦片。`hdrToning` 会扁平化整个图像（合并所有图层，`hdr_toning_flattens` 已验证）、且仅 16-bit/RGB 可用（CMYK/Lab 被拒，`is_enabled` 在无文档时为假），一键会破坏图层结构，故不接为移动端一键项。

**未纳入本批**：三项的完整对话框参数面（阴影半径/色调、替换颜色的 Lab 范围与取样点、匹配颜色的源文档/图层选择）、逐参数滑杆编辑，列为待定决策；不伪造参数控件。

## 5. 组件与命名

- 共享宿主：`EditorDock`（空闲态一级工具条）、`EditorEditHead`（工具态：✕ + 二级分类/读数 + ✓）、参数面（各工具自己的平铺内容）。
- 底部两态共用 `EditorBar`（同一 56pt 条、同一底色）与 `EditorBarIcon`（✕/✓ 同一尺寸）；参数条的瓦片统一用 `PanelTile`（图标/比例字形 + 标签 + 选中橙字与 2pt 下划线），二级文字切换统一用 `PanelTab`，滑杆行统一用 `PanelSliderRow`，面板内缩统一用 `.editorPanel()`。新面板不另写这几套样式。
- 作用域表达共用 `SelectionScopeBadge`（面板内“作用于选区”）与 `SelectionScopeChip`（画布顶部“选区已启用 · 清除”）；选区工具本身是 `SelectionPanel`（智能/矩形/套索三种方法共用一张面板与同一套脚位）。
- 纯逻辑值类型：`EditorTool`、`PanelLayout`、`CropInteraction`、`WorkspaceLayout`。
- 命名规则：
  - 类型 UpperCamelCase，成员 lowerCamelCase；
  - 平台专属类型才带平台前缀（`AndroidNativeSurface`、`HarmonyNativeSurface`）；
  - 环境变量/构建项 SCREAMING_SNAKE_CASE；
  - 产品代码不出现 `Spike` 字样（见 “产品毕业”）。
- 所有图标使用自有资源，不依赖 SF Symbols 名称在跨端可用。

## 6. CrossSwift 可行性（鸿蒙迁移最小切片已验证）

- iOS（原生 SwiftUI）：一级工具条、二级胶囊、参数面、预设网格、滑块数值/还原、按住对比，全部是标准能力，无阻塞。
- Android：共享 SwiftUI 经 CrossSwift 转 Compose 已端到端验证（见变更记录第五/六刀）；基础控件、图标白名单、交互均可用。
- 鸿蒙：**最小垂直切片已在 6.1 模拟器跑通**（2026-12-09，见变更记录第十四刀）。证明三件事：
  1. 一份只用 `SwiftUIRuntime` 原语写的 SwiftUI 视图，经 `HarmonyRuntimeProbe` 的 `Renderer` + `HarmonyBackend` 能在 ArkTS 页渲染出真实节点树（Text + Button）；
  2. 视图里的 `nativeSurface` 语义节点被 ArkTS 宿主定位成一个有正确尺寸/标识的画布节点（`id=swift-native-surface-1`，260vp 高）；
  3. SwiftUI 按钮交互（`@State` revision 递增）经 ArkUI 事件回传 → Swift renderer → 树重绘 → 画布节点属性（颜色/rev）变化，全链路通，点三次 revision 0→3、颜色蓝→绿→黄→红循环正确。
  - **真实像素也已验证**（2026-12-09 续）：把 ArkUI 背景色模拟换成真正的 `XComponent`（`libraryname: 'swiftprobe'`）+ `canvas_slice.cpp` 的 `OH_NativeWindow` → `RequestBuffer` → `OH_NativeBuffer_FromNativeWindowBuffer` → `MapAndGetConfig` → 填 RGBA → `FlushBuffer` 全链。点按钮 revision 0→1，画布从蓝底斜纹变绿底斜纹（斜纹证明是 buffer 像素而非背景色）。至此"SwiftUI 能拥有并驱动画真实像素的 XComponent"端到端成立。
  - **引擎本体接入也已验证**（2026-12-09 再续）：用 `CROSS_PROBE_ENGINE=1` 把 PhotoCraft 的 52MB FFI（`pc_engine_*` C ABI）链进 `libswiftprobe.so`，在 XComponent 回调里 `pc_engine_attach/create/clear`，SwiftUI revision 通过 `canvasPaint` 调 `pc_engine_clear` 由引擎 wgpu 真实渲染。实测点按钮 rev 0→1→2，画布红→绿→蓝循环（全部是引擎 wgpu clear+present 的像素）。**关键坑**：`pc_engine_clear` 内部已 `queue.present(frame)`，不要再调 `pc_engine_present()`（它需要 active document，无 document 时返回错误并覆盖回默认色）——这是起初"引擎调用全成功但画布不变蓝"的根因。
  - **性能实测（回答"渲染层用 CrossSwift 是否有性能损失"）**：引擎 `clear+present`（命令→像素热路径）单次 **1.4–3.6 ms**（6 次采样，均值约 2.7ms，鸿蒙 6.1 模拟器软件 GPU）。计时器只包裹 `pc_engine_clear` 本身——这段时间内 **CrossSwift 完全不参与**，是纯 native wgpu C ABI。架构结论：**图片渲染层从未走 CrossSwift**；CrossSwift 只负责 UI 控件树和 `nativeSurface` 节点定位，像素始终由引擎直接画到 `OHNativeWindow`。所以不存在"渲染走 CrossSwift 的性能损失"；CrossSwift 引入的仅是 UI 状态变化时的一次性树 diff（交互时毫秒级、非每帧），画布像素不经 CrossSwift 序列化。
  - **文件桥接已补齐**（2026-12-09 续）：之前 `pc_engine_import_path('/data/local/tmp/...')` 返回 -2 是沙箱路径权限问题，不是画布问题。现在 probe 走 `picker.DocumentViewPicker` / `photoAccessHelper.PhotoViewPicker` → `fileIo.open(uri)` → `engineImportFd(fd)` → `pc_engine_import_fd` → `pc_engine_present`，并补一条 **SwiftUI → ArkTS 平台服务反向通道**：SwiftUI 按钮调 C ABI `arkts_platform_open_file()` / `arkts_platform_open_photo()`，native 回调 ArkTS 注册的 picker handler，选择完成后 fd 回传引擎。真实图片能作为活动文档显示在 CrossSwift 拥有的 XComponent 画布里；这是后续逐面板迁移的前提（打开照片后才有可编辑文档）。
  - **第一个面板已迁并跑通**（2026-12-09 续，见第十八刀）：`历史`面板由 SwiftUI 视图渲染（标题、真实历史行、当前步 ✓、刷新按钮、点击跳转）， ArkTS 只做适配：`engineHistory` 取真实 JSON、`swiftUpdateHistory` 把标签推回 SwiftUI、`engineExecute('history.selectState')` 跳转。导入图片后面板显示 `✓ 1 Open`，点击无崩溃。这证明"ArkUI 面板 → SwiftUI 面板"的迁移不是只画静态壳，而是接真实引擎数据与命令。
- 双实现分叉的定性：不是 CrossSwift 能力死路，是历史选择固化成的技术债（当年 `conclusion.md` 记 "Harmony UI host unproven"、pitfalls P-004 缺少 XComponent GPU surface，画布只能原生，UI 顺手原生）。`SwiftUIHarmony` 后端一直存在（HarmonyBackend + CrossSwiftUIHost.ets），工作区未提交草稿正在补 XComponent 桥。代码量可控（适配层约 500–1000 行），成本在端到端验证与双端回归，不在写代码。
- 迁移决策：先切片（已做，通过）→ 再逐面板迁；画布 native 绘制是下一关。维持双实现则继续以 iOS 共享 SwiftUI 为参照逐项对齐 ArkUI。
- 需要专门验证的点（全量迁移前）：
  1. 横向工具条嵌在纵向滚动参数面里的嵌套滚动；
  2. 参数面高度/拖拽收起（sheet detent 或等价实现）；
  3. 滑块数值标签与单条还原的命中区域；
  4. 覆盖层 z-order 与点击穿透（历史问题）；
  5. 大量缩略图时的滚动性能；
  6. 图标资源（已由 CrossSwift 符号白名单 406 个覆盖）。
- 约束：共享视图只用保守的 SwiftUI 原语（HStack/ScrollView/Slider/Overlay/GeometryReader），不用平台专属 API。

### 6.1 迁移到 CrossSwift 后仍需补齐的能力（差距清单）

画布桥（本节已验证）不是主要成本，下面是全量迁移真正要做的：

1. **引擎接入（PhotoCraft 侧适配，非 CrossSwift 缺陷）**：把 `editor_surface.cpp` 的 attach/create/present 接到 `nativeSurface` 节点的 `XComponent`。引擎本体与 C ABI 不变。
2. **平台服务桥**：文件选择 / 相册 / 相机 / 导出。PhotoCraft 鸿蒙端现用 `picker`、`photoAccessHelper`、`fileIo`；Swift 协议无法被 ArkTS 直接实现（P-006），需在 Swift 协议下加 C ABI，ArkTS 侧做 adapter。**文件桥已按此模式打通**（第十七刀）：SwiftUI 按钮 `@_silgen_name("arkts_platform_open_file")` / `arkts_platform_open_photo` → C++ 调已注册的 ArkTS handler → `DocumentViewPicker` / `PhotoViewPicker` + `fileIo.open` → `engineImportFd(fd)` → 引擎。相册之外的文档选择/相机/导出沿用同一 handler 模式扩展。
3. **交互与手势**：缩放/平移/双击复位、触摸事件从 XComponent 转发到引擎（`DispatchTouchEvent` 目前是空实现）。
4. **UI 控件逐面板迁移**：历史、31 滤镜已迁（第十八/十九刀，真实数据+引擎命令）；28 调色、选区、消除、马赛克待迁；iOS 已验收的 52 项行为需在鸿蒙重做对齐。
5. **工程化**：帧驱动生命周期（surface 创建/销毁/resize、后台恢复 device loss）、中文 IME composition/commit/cancel、SF Symbols 覆盖（白名单已 406 个）、暗色主题、发布与 CI。
- 性质：画布桥已经是"已验证"，剩余是平台服务 + 交互 + 逐面板迁移的体力活。一次性投入换长期单一真源，消除"假可点"这类双实现漂移。
- 归属澄清：CrossSwift 是 GitHub 公开仓库（`github.com/crossswift/crossswift`）、MIT 许可（Copyright 2025 LiJianying），贡献与修复可回流上游、所有人可用；PhotoCraft 侧的适配层留在自己仓库。当前画布桥改动在 probe 内（未提交）。

### 6.2 滤镜面板迁移契约（第十九刀）

- 目标：继历史面板之后，把 31 种智能滤镜库迁到 SwiftUI，保持“数据由宿主给、SwiftUI 只渲染与请求、引擎命令仍在 ArkTS adapter”的同一模式；不把平台 API 或引擎 C ABI 塞进视图。
- 数据契约：ArkTS 通过新导出 `swift_update_filters(text)` 把目录与状态推回 SwiftUI。每行一条记录：`status|<文案>`、`selected|<filterId>`、`filter|<id>|<title>`。SwiftUI `FilterPanelView` 解析成状态行 + 两列按钮网格，选中项以 `✓` 前缀反馈；首次 `.onAppear` 通过 C ABI `arkts_platform_load_filters()` 主动拉一次。
- 命令契约：SwiftUI 点击按钮通过 C ABI `arkts_platform_apply_filter(id)` 把 id 交给 ArkTS adapter；adapter 按 `FilterCatalog.ets` 同构的 `{command, params}` 表走 PhotoCraft 原命令链：`filter.convertForSmartFilters {}` → `filter.<kind> <默认 params>`；同滤镜再点用 `layer.smartFilter.setParams {"index":0,"params":{...},"coalesce":"crossswift-filter"}`，换滤镜或参数化滤镜重入先 `layer.smartFilter.delete {"index":0}` 再重新 add；每次成功 `enginePresent()`，随后刷新历史与面板状态。
- 验收点：① 未导入图片时状态明确提示，按钮不伪造“已应用”；② 导入真实图片后 31 项齐全、文本不截断、按钮可点；③ 点击后历史新增滤镜步、画布像素变化、状态行显示滤镜名与“可再编辑”；④ 切换滤镜不叠加第二个智能滤镜；⑤ UI 结构与截图确认面板、画布、历史三块无重叠/遮挡。

### 6.3 产品端统一 UI 层决策（ADR-013，第二十刀规划）

用户决定：三端吃同一份 SwiftUI 源码，鸿蒙产品端改用 CrossSwift，缺什么改 CrossSwift；probe/spike 保持测试用途，不进产品。本节记录决策依据、缺口清单与构建路径验证，作为后续实施的输入。

- **限制文档核查结论**：crossswift 仓库零"勿改/只读"指示；ADR-001 原文即"Android/Harmony 用 CrossSwift"，不是阻力。真正阻力是三处历史结论——`conclusion.md` 的"SwiftUIHarmony host is still unproven"、`README.md` 的"no XComponent surface callback"、`pitfalls.md` P-004（open）。均已更新：前两处改为"probe 已验证、产品正在迁移"，P-004 标记 closed；新增 ADR-013（accepted）记录方向调整，明确 iOS 继续用 Apple SwiftUI 不变。
- **缺口清单（产品端 `mobile/harmony` → 共享 SwiftUI）**：
  1. **Swift 编译链**：Android 用 `build-swift.sh` + SwiftPM `--triple ...-android23` 编 `libPhotoCraftMobile.so`；鸿蒙产品端已由 `mobile/harmony/build-swift.sh` 补齐（见第二十五刀）。正式路径仍是 `CrossXcodeBuild` 的 `-destination generic/platform=HarmonyOS`，但它要读一个 xcodeproj，而产品目前只有 SwiftPM 包，所以先用脚本把 object 编出来、由 CMake 直链。
  2. **Harmony host 挂载 Swift 树**：需把 probe 的 `swift_mount_gallery`/`resize`/`gallery_event`/`unmount` 一套（`@_cdecl` + ArkTS `GalleryElement` + NAPI update 回调）产品化到 `mobile/harmony`。产物 UI 应直接挂载共享 `PhotoCraftDemo` 视图树，而非 probe 手写 stub。
     - 2026-12-10 更新（阶段③ Swift 侧已落地，native/ArkTS 侧仍缺）：共享源码新增 `photocraftHarmonyCreate(rootPath)`（放在 `PhotoCraftDemo.swift` 末尾、`#if os(Android)` 块之外）与 `HarmonyHostBridge.swift`（`photocraftHarmonyConfigure/Resize/Event/Unmount`）。前者构造同一个 `PhotoCraftDemoView(library:)` 并经 `HarmonySurfaceHost.retain` 交付根视图；后者安装 `HarmonyHost.activeHostMountHandler`，用 `HarmonyBackend` + `Renderer` 把视图树推到 JSON update 通道，并转发尺寸/手势/文本事件。全部由 `PHOTOCRAFT_HARMONY` 守卫（`CROSS_SWIFTUI_HARMONY=1` 时才定义），iOS 的 Apple SwiftUI 与 Android JNI 路径不变。**已验证**：Harmony 交叉编译编译阶段通过，`nm` 在 23 个共享 .o 与归档中确认 5 个 cdecl 符号均为 `T`。**未完成**：产品端 NAPI 模块与 ArkTS 树渲染组件，尚无 HAP 端到端渲染。→ 已完成，见第二十五刀。
  3. **nativeSurface → XComponent 画布**：共享源码的 `CanvasController` 实现 `AndroidNativeSurfaceDelegate`（Android 专属 surface 协议），鸿蒙无此协议。需为鸿蒙补一个 surface 适配：让 `nativeSurface` 语义节点持有 XComponent，事件经 C ABI 转发引擎；probe 的 `canvas_slice.cpp` 已验证可行。**→ 已完成（第二十七刀，见变更记录）**：CrossSwift 已把 Android 三个 surface 名字 typealias 到 Harmony 版，`HarmonySurfaceCompat.swift` 导出 `harmonySurfaceDidCreate/DidChange/WillDestroy/RenderFrame`；产品侧 `editor_surface.cpp` 的 XComponent create/change/destroy 在 `HarmonyAppHostMounted()` 为真时经新增的 `photocraftHarmonySurfaceToken()` 取 token 并调用 C ABI，`CanvasController` 成为窗口唯一 owner，默认 ArkUI 页仍走 C++ `pc_engine_attach`。自动化独立验证证据：`libentry.so` 反汇编见 `Attach`/`Detach` 对三个 C ABI 的 `bl` 调用点；hilog 同时出现 `canvas 1320×2230 forwarded to Swift surface 1`（共享页）与 `canvas 1320×2622 attached=1`（默认页）。
  4. **平台服务 C ABI**：文件/相册桥 probe 已验证（`arkts_platform_open_file/photo`），需产品化；相机/导出/AI/中文 IME 沿用同一 C-ABI-handler 模式补齐。
     - 2026-12-10 补充（阶段④缺口 4，进行中，未收口）：并行会话已在产品侧落地 picker 桥——`EntryAbility.ets` 注册 `registerUiRequest` 分派 `'open'/'photo'`，ArkTS `DocumentViewPicker`/`PhotoViewPicker` 取 URI → `fileIo.open` 拿 fd → NAPI `pickedDocumentFd`/`pickedImageFd` → Swift `photocraftHarmonyPickedDocument/PickedImage`（`pc_engine_open_pcraft_fd`/`pc_engine_import_fd` 引擎复制 fd，ArkTS 立即关自己的副本）。`libentry.so` 已含上述 C ABI 与 NAPI 导出（`llvm-nm` 实证）。**发现缺口**：共享源码可发出 5 个字面 `pc_ui_bridge_request` 名——`open`/`photo`/`library-select`/`batch-select`/`photo-layer`——而 ArkTS 分派仅覆盖 `open`/`photo`。`library-select` 是共享树首页「导入照片或项目」卡、`batch-select` 是批处理「选择照片」、`photo-layer` 是相机面板取图；共享源码丢弃这些调用的返回值（`_ = ...`）， unanswered 即"能点但没反应"的假可点控件，违背本工程约束。新增 `mobile/tools/harmony-bridge-audit.sh` 作为门禁（实测 exit 1，列出 3 个未覆盖名）：要么在 `EntryAbility.ets` 接上这三条、要么把对应控件灰显。**本轮未改这 5 个并行会话占用文件**（符合"不丢改动"）；设备 hdc 链路本轮失联，无法做运行时截图/hilog 验收，见变更记录。
     - 2026-12-10 13:26 更新（本轮补齐）：上述 3 个未接请求已接通——`library-select`/`batch-select` 走 `PhotoViewPicker` 多选（最多 30 张），URI 内容由 `copyIntoApp` 复制进 app 自有 files 目录，JSON 回传 Swift `photocraftHarmonyPickedBatch`（复用 Android `nativeBatchPicked` 的 library/batch 两条分支）；`photo-layer` 单选复制后回传 `photocraftHarmonyPickedPhotoLayer`，经 `file.placeEmbedded` 作为图层加入当前文档，不替换。`harmony-bridge-audit.sh` 现 emitted=5 / answered=5，exit 0。`llvm-nm`/`llvm-objdump` 在 `libentry.so` 确认 4 个新 cdecl 均为 T 且有真实 `bl` 调用点；Swift 交叉编译与 `hvigorw assembleHap` 均通过。**运行时验收仍未完成**：模拟器 13:00 后 hdc 链路失联，重启 server/实例均未能恢复 127.0.0.1:5555，无截图/hilog 证据。
     - 2026-12-10 17:06–17:12 更新（运行时验收 + 取消缺陷修复）：磁盘恢复到 64Gi 空闲后重启模拟器成功，`hdc -t 127.0.0.1:5555` 恢复；安装 13:26 构建的 HAP，`aa start ... --ps shell "true"` 打开共享树，点「导入照片或项目」→ hilog 出现 `host request 'library-select' dispatched to the Harmony picker`，系统照片选择器真实弹出（`/tmp/pc-picker-1706.jpeg`），派发链端到端证实。**发现缺陷**：模拟器图库为空，取消选择器后共享树卡片永久停在「正在导入…」（`/tmp/pc-after-picker-1706.jpeg`）；Android 侧 `PhotoCraftActivity.kt` 在选图取消时回传空 `paths`，Swift 用它清 `library.importing`，鸿蒙侧此前只记日志、不回传，控件被 `.disabled(importing)` 锁死，比"假可点"更糟。**修复**：`EntryAbility.ets` 新增 `reportMultiCancelled(what)`，在 `library-select`/`batch-select` 返回空 URI 或抛异常时经既有 `pickedBatch({paths:[], library:...})` 回传，不新增 C ABI；重建 HAP（`BUILD SUCCESSFUL in 3 s 41 ms`）后重装，同样路径取消 → `dumpLayout` 与截图（`/tmp/pc-cancel-fixed.jpeg`）均显示卡片复位为「导入照片或项目」。**仍未验证**：模拟器图库为空，5 个请求中只有 `library-select` 有真实运行时派发证据；选中照片后的 fd / app-owned paths 回传、`open`/`photo`/`batch-select`/`photo-layer` 的运行时路径仍需在有素材的设备上验收。
- **三端选区面板对齐（2026-12-10 18:00–18:37，本轮）**：逐面板对标 iOS 基准（`PhotoCraftIOSDemo.swift` 的 `ContentView`）与共享源码（`PhotoCraftMobile/PhotoCraftDemo.swift`，Android/鸿蒙吃这份）时发现一处真实差异——iOS 选区面板底部有「✕ 智能/矩形/套索 ✓」方法行，共享源码没有。根因：iOS demo 的 `isEditSession`/`footEntries`/`footEntrySelection`/`selectFootEntry` 及 `AIPanel` 接线都含 `showAI` 分支并传 `selectionMethod`/`feather`/`hasSelection`+回调，共享源码缺这 5 处（虽有等价的 `SelectionPanel` 三态 UI、`ViewTransform.documentRect`、`executeFull` 基础设施）。已在共享源码补齐全套：选区方法状态与拖拽状态、`DrawnSelectionShape`+`SelectionOutlineView`（蚂蚁线）、`commitDrawnSelection`/`runSelectionCommand`/`runSelectionOp`/`applyFeatherToSelection`/`refreshSelectionState`、画布 DragGesture 的 rect/lasso 分支、`ViewTransform.viewPoint/viewRect/documentPoint`、foot 四处 + AIPanel 接线。**不动 iOS**（iOS 用独立 demo 视图树，符合"iOS 不改"），只改共享源码，Android/鸿蒙同时受益。**验证**：`build-swift.sh` 交叉编译 EXIT 0；`hvigorw assembleHap` BUILD SUCCESSFUL；`gradlew assembleDebug`（`--no-daemon`，NDK 环境变量需当次传入）BUILD SUCCESSFUL。鸿蒙实测端到端打通（`/tmp/pc-sel-fixed.jpeg` 方法行、`/tmp/pc-rect.jpeg` 切换、`/tmp/pc-rect-drawn.jpeg`/`/tmp/pc-hfinal.jpeg` 虚线轮廓+选区已启用+反选/全选/羽化当前/清除选区+对勾变橙）。Android 实测：方法行与切换正常（`/tmp/pc-android-sel2.png`/`/tmp/pc-android-rect2.png`），但画布拖拽画选区**未打通**——见变更记录阻塞说明。**未做** crossswift 改动（遵守"可复用组件放 craft-libs"的边界，本轮修复全在 PhotoCraft 自身仓库）。
- **兼容性验证（静态 musl 工具链试编译共享源码）**：`import SwiftUI` 兼容层在 `CROSS_SWIFTUI_HARMONY` 下自动 re-export `SwiftUIHarmony`，共享源码无需改 import——这是好消息。手工逐模块 swiftc 编译时 `SwiftUIHarmony` 访问 `SwiftUIRuntime` 的 `package` 级成员（`hasLayoutAnimation`/`plainTextField`）失败，属构建方式问题（SwiftPM 同 package 放行），不是代码缺陷；结论是产品端必须用 SwiftPM/`CrossXcodeBuild` 正式构建，不能靠 probe 式的手工逐文件编译。
- **probe 保持测试用途**：`Examples/HarmonyRuntimeProbe` 和所有 `docs/mobile/spikes/S*` 继续作验证/demo，不把其中任何 Swift stub、Gallery 壳、诊断 NAPI 引入产品代码。产品代码只吃 `mobile/Sources/PhotoCraftMobile` 的共享源码 + PhotoCraft 专属的薄宿主层。
- **实施顺序（下一步）**：先打通"鸿蒙产品端编译共享源码并挂载最小视图"的地基（缺口 1+2），验证 UI 树能在产品 HAP 上渲染；再接画布（缺口 3）与文件桥（缺口 4）；最后逐面板替换共享视图、用 UI 截图对齐验收。

## 7. 验收矩阵（Phase 1：iOS）

| 能力 | iPhone SE 用例 | iPad 用例 | 证据 |
|---|---|---|---|
| 工具条滚动与选中 | 点到每个工具，面板正确切换 | 右侧栏/底部布局正确 | 截图 |
| 调整滑块 | 数值、还原、单次拖动一步撤销 | 同上 | UI 用例 |
| 裁切 | 新建/移动/缩放/应用/取消 | 同上 | UI 用例 + 截图 |
| 文字 | 创建图层并出现在图层列表 | 同上 | UI 用例 |
| 选区/AI | 检测结果、设为选区 | 同上 | UI 用例 |
| 变换 | 旋转/翻转/缩放后可撤销 | 同上 | UI 用例 |
| 移动 | 拖动一个图层，一步撤销 | 同上 | UI 用例 |
| 画布稳定 | 打开/关闭任何面板，画布 frame 不变（面板覆盖、脚位等高） | 同上 | UI 用例断言 frame |

## 8. 阶段

- **Phase 0（本文件）**：确认交互契约与待定决策。
- **Phase 1**：iOS 共享 UI 实现与验收；不动 Android/Harmony。
- **Phase 2**：产品结构毕业——已完成（2026-12-08，零行为变更）：`mobile/spike/` → `mobile/`，包与目标 `PhotoCraftMobile`，iOS 应用 `PhotoCraft.app` / `dev.photocraft.mobile`，测试用环境变量 `PC_UI_*`；未用的演示 surface crate 已移出构建，源码暂留在 `mobile/spike/rust/`。
- **Phase 3**：CrossSwift 兼容性探针（Android 先行，鸿蒙随后）。
- **Phase 4**：鸿蒙产品迁移。

毕业已完成，Phase 1 可以开始。

## 9. 待定决策

1. 移动模式是否需要参数面（当前倾向：不需要，仅提示胶囊）。
2. 历史面板在 iPhone 上是否继续用 sheet（当前倾向：是）。
3. AI 结果在关闭参数面后是否常驻（当前倾向：常驻，状态栏显示数量）。
4. 图层面板的重命名/排序/删除是否进本轮范围。
5. ~~产品毕业与交互实现谁先做~~：已定——先做机械毕业（已完成），再做交互。

## 6.4 阶段③实施清单（产品端统一 UI 挂载，已调研确认接入点）

- **目标**：鸿蒙产品端（`mobile/harmony`）挂载共享 `PhotoCraftDemoView`，替换手写 ArkUI；画布保留 native XComponent+引擎，probe 不进产品。
- **宿主机制选择**：用 CrossSwift **正式 Harmony host**（`Sources/CrossXcodeBuild/HarmonyBuilder.swift` 生成的 `swift_mount_surface` / `swift_mount_app` + `HarmonyHost.mountRootView` + `Renderer` + `HarmonyBackend`），**不用** probe 的自定义 `swift_mount_gallery`。理由：正式 host 支持多 surface、资源目录、颜色方案、文本测量（`harmony_measure_text`），是产品级路径；probe mount 是验证壳。
- **共享根视图入口**：`PhotoCraftDemo.swift` 已有 JNI cdecl `photocraftNativeCreate`（2491 行）构造 `PhotoCraftDemoView(library:)` 并 `AndroidHost.retain`。鸿蒙需要一个等价 cdecl（如 `photocraftHarmonyCreate(rootPath: String)`）构造同一个 view 并 `HarmonyHost.mountRootView(AnyView(...))`——放在产品端薄 Swift bridge 文件，不改共享源码的视图主体。依赖：`MobileLibrary(root:)`、`androidNavigation`、`sharedCanvas` 等共享全局状态；需确认这些在 Harmony 编译下可用（本轮编译已通过，说明符号齐全）。
- **构建接入**：产品端 `mobile/harmony/entry/src/main/cpp/CMakeLists.txt` 当前只编 `editor_surface.cpp` 一个 so。阶段③要：① 把本轮产出的共享源码 .o（23）+ CrossSwift .o（122）+ 静态 Swift/Foundation musl 归档链进产品 native 模块（**按 probe 已验证的 object 直链路径，不走 SwiftPM .so**——static musl libc++ 非 PIC，dynamic so 链接会报 R_AARCH64 relocation）；② 新增 Swift bridge cdecl + NAPI 宿主桥（复刻 `Examples/HarmonyRuntimeProbe/entry/src/main/cpp/gallery_host.cpp` 的 `MountGallery/ResizeGallery/GalleryEvent/UnmountGallery` + `harmony_measure_text`，换成正式 host 的 `swift_mount_surface` 等）；③ ArkTS 页面用 `CrossSwiftUIHost` 组件承载共享树（`Sources/SwiftUIHarmony/ArkTS/CrossSwiftUIHost.ets` 已是正式组件）。
- **阶段④接口**：`HarmonySurfaceCompat.swift` 已导出 `harmonySurfaceDidCreate/DidChange/WillDestroy/RenderFrame` C ABI，供 native XComponent 回调驱动 SwiftUI 侧 `CanvasController`（`pc_engine_attach` 走 native，delegate 仅同步状态）；文件桥沿用 probe 验证的 `photoAccessHelper` + `fileIo.open` + `pc_engine_import_fd`；`pc_ui_bridge_request`/`pc_ime_log` 的 Harmony native 实现待补（对齐 Android `ai_jni.cpp` 96/251 行）。
- **验收**：按 6.2 契约，模拟器 6.1（hdc 127.0.0.1:5555）截图 + `uitest dumpLayout` 对齐 iOS/Android 的十组工具坞、参数面 tile、✕/✓ 底栏；确认无"假可点"。

## 6.5 组件闸门：面板组件在鸿蒙的行为验证

6.2 的验收要求"截图 + `uitest dumpLayout` 对齐 iOS/Android"，但逐面板截图只能说明"这一屏看起来对"，不能说明某个组件在鸿蒙上行为正确。阶段⑤之前先在 crossswift probe 里立一个**组件闸门**（`Examples/HarmonyRuntimeProbe`，页面内"组件闸门"入口），把编辑壳真正依赖的四类结构单独跑一遍，每类用自己的状态行读数，失败时指向组件而不是"整屏不对"：

| 用例 | 结构 | 断言（全部在模拟器实测） |
| --- | --- | --- |
| A | 水平工具坞嵌在竖向页面里 + 参数面滚动 | 点瓦片改状态；坞横滚（49→32px）不带动页面；参数面在页面内独立滚动；从画布起手才滚页面 |
| B | 面板覆盖在 `nativeSurface` 之上 | 覆盖层在上层、可点（计数变化）、几何落在 surface 边界内 |
| C | 两列参数瓦片网格 | 选中态重绘标签（`✓ 瓦片 8`） |
| D | 滑杆行（数值标签 + 还原） | 点轨道改值（→85）、还原回默认 |
| E | `DragGesture` 区域 | 收到指针流（`drag 68`），不是一次点击 |

工具坞的瓦片是 `PanelChrome.swift` 里 `PanelTile` 的**拷贝**（symbol 在上、小字在下、`.buttonStyle(.plain)`、`contentShape(Rectangle())`、选中态 accent + 18×2 下划线），不是自造的形状——闸门必须量最终要落地的那个组件。实测截图确认选中态的 accent 图标/文字与下划线都正确。

闸门在建立过程中抓出两个真缺陷，都已修：

1. **`DragGesture` 在鸿蒙上退化成点击**。`HarmonyBackend` 把所有接受指针输入的 `group` 一律标成 `button`，于是裁切框、选框、画布位移这些拖拽全部只触发一次 tap（Android 走 `dragArea` 所以没暴露）。改为"有 tap action 才是 button，否则是 `dragArea`"，两个宿主都在透明区里按 `phase|x|y`（根坐标）上报事件 19，`HarmonyBuilder` 在 surface 与 app 两条事件路径都映射。
2. **CrossSwift 把"画了东西的 label"当成纯文本**（`Element.hasOnlyTextContent`）。判据只查子节点，而形状没有子节点，于是 `ZStack { RoundedRectangle.fill(...); Text("滤镜") }` 被判定为"只有文字"，默认样式的按钮随即走原生标题捷径，卡片被丢掉——Android 与鸿蒙都受影响（`usesNativeDefaultButton` 默认 true）。现在按 kind 判定：图形/路径/渐变/图片/嵌套按钮一律不是文本。单测 `testCompositeLabelButtonKeepsItsPaintedCard` 在旧判据上失败、新判据上通过，`SwiftUIRuntimeTests` 231 项全绿。

一个**已知偏差，未改**：`DefaultButtonStyle` 会给复合 label 加自己的内边距与描边背景，Apple 对自定义 label 的默认样式不加；产品端 `PanelTile` 等都用 `.plain`，所以这条不影响面板，属 CrossSwift 跨平台设计的既有取舍，改动它需要单独一轮评估。

## 6.6 面板文案与空间规则（三端一份）

面板外壳与内容已经三端共用，所以这两条规则写在共享源码里，而不是各端各写一遍。

**文案：面板只说话时才有话说。** 成功一律静默——画布是结果，再写一行「已应用 X」「可再编辑」只是噪音；教程式说明（「作用于当前像素图层，一步可撤销」「点瓦片添加：X」「为照片添加标题或说明文字」）同样删除。唯一保留的是**拒绝**：命令失败、条件不满足、能力不可用。拒绝文案有两条硬约束：① 中文用户语言，不出现引擎命令 id；`command \`x\` is not available right now: ` 这层自动化包装在 `humanError(_:)` 里剥掉（历史上 `DesktopToolPanel.swift`、`Index.ets` 各一份；`Index.ets` 已于 2026-12-11 阶段⑤退役删除，此处保留原文作历史记录）。② 说人能做的那一步（「请选择有像素的图层」），不说引擎内部状态。

**空间：同层级永远一行，不同层级才分行。** 所有同级瓦片（校正 5 项、透视 2 项、滤镜族、族内滤镜、文字颜色、文字对齐）都放在 `PanelStrip` 里——`ScrollView(.horizontal)` + `HStack`，宽了就横滚，**不换行、不缩小、不隐藏**。分行只表达层级差异：族 → 族内滤镜是两层，所以两行；`校正` 的 5 个瓦片是一层，所以一行。此前的折行是因为用固定 `HStack` 手排 2+3，空间不够时被父级压成两行。

面板高度跟着内容走：`AdaptiveWorkspace(inspectorHeight:)` 里 `文字` 需要 340pt（输入框 + 字号 + 颜色 + 对齐），200pt 会把输入框裁掉——鸿蒙实测发现并修正。

底部面板贴底、按内容高度，剩余高度不铺半透明底板，直接留给画布（与 iOS 的 ZStack bottom 行为一致）。内容高于上限时，**参数面在上、切换器在下，参数面自己滚动**：智能滤镜库的滚动区 `smartFilterScrollHeight` 封顶 230pt（波浪 7 个参数实测可滚到「振幅最大 / 类型 / 边缘」），细节面板的 surface 封顶（黑白 6 通道实测可滚到「洋红」），族/kind 切换器固定在面板底部，不再被长参数挤出屏幕。`inspectorHeight` 按面板类型给内容高度：图层 360、文字 340、调色·细节 360 / 其它 180、桌面工具 340、变换 320、其余 200。

**工具面板一律是贴底抽屉，不是对话框。** 面板全宽、无圆角、无左右边距，底边落在脚位（`EditorDock.height`）之上；选区面板也走同一容器，不开浮层卡片、不压暗画布。面板内不放大号主按钮：需要整体提交的工具用脚位 ✓（文字为空时 ✓ 置灰，一次 `type.create` 成层），✕ 关闭并丢弃草稿。面板也不画自己的标题行或「关闭」——工具名在坞里，关闭/确认只在脚位；选区面板的 ✓「保留选区」与 ✕「清除选区」都走同一个关闭函数。

**一个表面组件。** 宿主只决定面板放在哪、占多高；底色、深色配色、裁切和命中形状由 `EditorPanelSurface`（`PanelChrome.swift`）提供，面板文件不写 `.background(MobileStyle.chrome)`。iOS 的编辑器面板与 Android/鸿蒙的 `AdaptiveWorkspace` 检查器都套这一个组件；历史、批处理和相机发现页是**页面**，用视图树切换，不用 `.sheet`/`fullScreenCover`。相机是根 Tab（图库/相机/项目），发现页没有 ✕，监看页用「相机」胶囊回发现。

**闸门。** `mobile/tools/panel-audit.sh` 在两个 iOS/Android/鸿蒙构建脚本开头执行：禁止应用页面用 `.sheet`/`.fullScreenCover`、禁止面板内 `Button("关闭")`、禁止面板自绘 chrome，并要求每个面板使用 `.editorPanel()`、两个宿主使用 `EditorPanelSurface`。新增工具面板时先过这道检查，再谈样式。

## 6.7 画布归属与像素命令闸门

**一个 XComponent 窗口只有一个 owner。** 共享 SwiftUI 树是唯一编辑页（2026-12-11 阶段⑤起，`pages/Index`、`FilterCatalog.ets`、`AdjustCatalog.ets` 已删除），`app.callback` 总是已注册，XComponent 的 create/change/destroy 一律走 `photocraftHarmonySurfaceToken()` → `harmonySurfaceDidCreate/DidChange/WillDestroy`，由 `CanvasController` 独占 attach/resize/detach。`editor_surface.cpp` 里的 `pc_engine_attach/create/present` 只作为 `HarmonyAppHostMounted()` 为假或 token 不可用时的兜底保留，正常启动不再触发；日志里默认启动应只见 `forwarded to Swift surface`，出现 `attached=1` 就是回退到了旧路径。C++ 与 Swift 不能各 attach 一次同一个 window。尺寸从像素除以挂载时的 `pixelsPerPoint` 换成 points 再过 C ABI，Swift 乘回去仍是原始像素。

**命令作用于什么，就在什么上面禁用。** 一次性校正、透视、内容感知消除只能作用于像素图层（`layer.list` 的 `raster`/`pixel`）。宿主把活动层的 `kind` 传进 `DesktopToolPanel.activeLayerKind`，组/文字/调整层上这些瓦片灰置但横滚仍可用；不再让用户点了才收到「请选择一个像素图层」。滤镜族不在此闸门内——它本来就需要先转换图层。退役前 `Index.ets` 的「自动消除」同样读活动层 kind；现在这条闸门只在共享源码 `DesktopToolPanel.swift` 里维护。

## 变更记录

- 2026-12-12（picker 素材自给自足：应用生成图 → 相册 → 选择器验收，10:30–10:35）：长期阻塞的"鸿蒙媒体库为空、picker 四条路径无素材无法验收"用一条自给链路解开——**让应用自己生成图片并存进相册，再把相册里的图选回来**。证据链：① 编辑器「完成→保存与导出→导出」调 `exportImage()` → `pc_engine_export_jpeg` 写沙箱 cache → `pc_android_publish_image` → 鸿蒙 `saveToGallery` → `photoAccessHelper.showAssetsCreationDialog`，系统弹出「允许"PhotoCraft Harmony"保存 1 张图片?」；② 允许后 hilog：`InsertAssetInDb insert success, rowId = 2`、`Photo createAssetsForApp success`、`saved to gallery: file://media/Photo/2/IMG_1797042837_001/PhotoCraft-1797042721735.jpg`，相册 `albumId_=11 / albumName_=PhotoCraft Harmony` 数量 1→2（再导一次→3）；③ 回图库页，"最近"从 0 张变 2→3 张；④ 点「导入照片或项目」弹出系统 PHOTO_PICKER，真实显示导出的两/三张花田人像；⑤ 勾选一张→完成，hilog `[picker] result: uris:["file://media/Photo/2/…/PhotoCraft-...jpg"]`、`picked library-select: 1 paths engine=0`——**library-select 路径端到端实证**（此前只有 open 有证据）。结论：鸿蒙**可以**创建图片并保存到相册（`registerPublishImage`→`saveToGallery` 已产品化），并用这条闭环给 picker 四条路径提供真实素材，不再依赖外部推图。**注意**：图库列表缩略图在模拟器上显示为灰色占位（`179…-0` 文件名可见），是模拟器缩略图解码问题，文件与 fd 真实可用（picker 与 engine=0 已证）。改动：此链路代码已在第三十六刀提交（EntryAbility `saveToGallery`、harmony_app_host `pc_android_publish_image`、index.d.ts `registerPublishImage`），本轮为运行时验收，不改代码。
- 2026-12-11（第三十五刀·一个面板表面 + 页面化，23:20–24:05）：上一刀的「选区改成全宽直角」只是壳的形状，不是统一。本刀把统一落到一个组件和一组闸门：① 新增 `EditorPanelSurface`（`PanelChrome.swift`），由它拥有面板底色、深色配色、裁切和命中形状；`AdaptiveWorkspace` 的检查器与 iOS demo 的七个面板分支都改用它，删掉每面板各自的 `.background(MobileStyle.chrome)` 与散落的 `.environment(\.colorScheme, .dark)`。② 选区面板删掉自带的「选区 / 模拟 / 关闭」标题行和 `onClose`，检测后端名移到状态行；✕ 清选区、✓ 保留选区，两者共用一个 `closeSelectionPanel`，并在关闭时恢复导航预览尺寸（此前脚位 ✓ 关面板不会恢复）。③ iOS 的历史与批处理从 `.sheet` 改为视图树内的页面：历史是编辑器内的整页覆盖（与共享源码一致），批处理是 `productContent` 的根分支，结果页关闭时再打开文档。④ 相机发现页删掉「关闭相机」✕，成为真正的根 Tab 页（宽窗走左侧栏、窄窗走底部 Tab）；监看页的「相机」胶囊回发现。⑤ iOS 相机与历史页的辅助功能容器加 `.accessibilityElement(children: .contain)`，否则容器 id 会盖住根 Tab 子按钮的 id。⑥ 新增 `mobile/tools/panel-audit.sh` 并接到 iOS/Android/鸿蒙三个构建脚本：禁应用内 `.sheet`/`.fullScreenCover`、禁面板内「关闭」、禁面板自绘 chrome，检查 `.editorPanel()` 与 `EditorPanelSurface` 两处契约。**验证**：三端交叉编译 EXIT 0（iOS `build.sh`、Android `build-swift.sh`、鸿蒙 `build-swift.sh`）；iOS iPad 截图：选区面板无标题/关闭（`/tmp/ios_sel_new.png`）、文字面板（`/tmp/ios_text-panel.png`）、滤镜面板（`/tmp/ios_filter-panel.png`）、批处理整页（`/tmp/ios_batch_page.png`）、相机发现页无 ✕ 且有根 Tab（`/tmp/ios_cam_disc.png`）；iOS UI 用例 `testAISubjectSelectionFeedsAdjustment`、`testRectSelectionDrawsScopeAndOutline`、`testTextPanelCreatesNamedLayer`、`testGeneralBatchCreatesSelectedCopies`、`testLibrarySelectionBatchAndReturnToEditor`、`testLibrarySurvivesRelaunchAndSupportsProjectEntry` 全绿。未做 CrossSwift 本体修改：本轮的差异都在 PhotoCraft 的视图树与宿主插件，CrossSwift 仍负责渲染共享树。

- 2026-12-12（第三十六刀·CrossSwift 本体修复，08:30–09:20）：此前多行 TextField、Material OutlinedTextField 与 Slider 的差异一直在共享面板里绕（自绘占位符、固定 52pt 高、Slider 外包 `maxWidth`、拖动靠静默 1.5s 合步），本刀改回 CrossSwift 本体：① Slider 的 frame 增加 `maxWidth: .infinity`，面板里的宽度补丁删除。② 多行 TextField 的量高改按 `lineLimit` 上限并随文本从一行增长（此前三行起步、安卓/鸿蒙还有 56pt 底），`.plain` 字段不再套 56pt 触控底。③ Android 宿主把 `.plain` 编进控件 JSON，渲染成无外框的 BasicTextField/透明容器，不再强制 Material OutlinedTextField。④ 鸿蒙 Slider 区分手势：移动发事件 11（未结束）、抬起/End/Click 发事件 20（结束），`swift_app_event` 两处分支据此派发 `onEditingChanged(true/false)`，一次拖动只产生一个合步键。⑤ 共享文字面板恢复 `TextField("输入文字")` 原生占位符，删掉自绘占位符与固定高度。**验证**：三端构建 EXIT 0；iOS 文字面板截图（占位符、一行高）与用例 `testTextPanelCreatesNamedLayer`、`testAdjustCloseRevertsSession`、`testTransformScaleSliderApplies`、`testLargePhotoDragIsOneHistoryStep` 全绿；安卓 arm64 装机后文字面板占位符/无外框输入/✓ 建层通过；鸿蒙 HAP 装机后同样通过，且亮度拖动后历史为 3/3 仅一条 Modify Brightness/Contrast，证明事件 20 生效。**未迁移**：画布（Android TextureView surface、鸿蒙 XComponent）与相机/相册/文件选择仍属平台宿主服务，CrossSwift 只承载 UI 树，见 6.7。
- 2026-12-11（第三十四刀·文字/选区面板同壳 + iOS 相机 Tab 与导入修复，22:00–23:10）：用户给 6 张截图追问四件事。① **图4 文字面板不和谐**：整宽橙色「创建文字图层」按钮和面板内提交不属于三层坞语言，也违反 4.1「✓ 一次 `type.create` 成图层」。文字草稿移入宿主（`textDraft/textSize/textColorIndex/textAlignIndex`），面板只留输入（固定 52pt、最多两行，占位文字由面板自绘——Android 的 Material 输入框不画 placeholder）、字号、颜色、对齐；脚位新增 ✓「添加文字」，文字为空时置灰，✕ 关闭并清空草稿；共享源码与 iOS 同一行为，iOS 用例改点 `editor.panel.done`。② **图2/3 选区是浮层对话框**：共享源码（Android/鸿蒙）把 `AIPanel` 装在 560×420 上限、12pt 边距、10pt 圆角的卡片里，与「参数面平铺、不画卡片边框」冲突。改为全宽、无圆角、底边落在脚位（`EditorDock.height`）之上的抽屉；iOS 本来就是抽屉，三端因此一致。**鸿蒙实测**：选区面板为全宽抽屉、脚位方法行原位（`/tmp/h5.jpeg`）。③ **图5 分割线**：`DetailAdjustPanel` 参数面与 11 个 kind 切换之间的 `Divider()` 删除，参数面在上、切换器在下，与图6 光效参考一致。④ **图1 相机 Tab 弹页**：iOS 用 `fullScreenCover` 打开相机，视觉上是从底部推出的模态；改为 `productContent` 内的一个目的地分支（与共享源码/鸿蒙一致），Tab 栏常驻、无上滑动画；`CameraControlView` 的 `dismiss` 换成宿主 `close` 回调，拍摄批次在页面切换后的下一主线程周期弹出。⑤ **iOS 打不开图片/文件**：图库「导入照片或项目」此前只弹 Files，且 `fileImporter` 只放行 `[.image]`，与卡片文案「照片 · .pcraft · PSD · 相册」不符。现在点卡片先选来源：从相册（`PhotosPicker`，最多 64 张，复制进库并生成缩略图）或从文件（`openFileTypes`：pcraft/psd/psb/tif/tiff/png/jpg/jpeg/heic）；从文件选中的 `.pcraft` 复制进 `Documents/Projects`（重名加 8 位后缀）并记入「项目」，照片与其它文档仍进图库。**验证**：iOS `build.sh` EXIT 0；`testTextPanelCreatesNamedLayer`（脚位 ✓ 建层）、`testLibrarySurvivesRelaunchAndSupportsProjectEntry`（相机 Tab 原地切换、关闭回图库）、`testRectSelectionDrawsScopeAndOutline` 全绿；iPad 截图确认文字面板已无面板内大按钮、脚位 ✓ 在空文本时置灰（`/tmp/ios_text2.png`）。两条仍读旧“成功状态行”的用例（细节反相、内容感知消除）改为按现行规则以图层列表为证据，前者同时先选 Background 像素层以符合“只在像素层可用”的闸门。鸿蒙 `build-swift.sh` + `hvigorw assembleHap`、Android `assembleDebug` 均成功，并装包实测：鸿蒙文字面板占位与置灰 ✓（`/tmp/h17.jpeg`）、✓ 一次 `type.create` 在画布生成 Hello 文本层（`/tmp/h13.jpeg`）、选区为贴底抽屉（`/tmp/h5.jpeg`）、细节面板无分割线（`/tmp/h15.jpeg`）；Android 选区为贴底抽屉（`/tmp/a3.png`）、文字面板占位与置灰 ✓（`/tmp/a6.png`）。

- 2026-12-11（第三十三刀·滤镜预设移植 + 调色/滤镜面板贴底布局 + 鸿蒙相册导出，08:00–09:00）：用户要求把 iOS 的滤镜/调色流程与面板布局对齐到 Android/鸿蒙，并解决此前 6 张截图的遗留项。① **滤镜预设移植到共享源码**：`selectGroup(.filter)` 进入预设模式而非智能滤镜库——脚位显示 ✕/原图/暖阳/冷调/青橙/漂白/褪色/✓（横滚 9 项），点预设创建或改同一个 `layer.newAdjustmentLayer.colorLookup`（`layer.setAdjustment` + `coalesce`），✕ 跳回进入时的历史点、✓ 保留；只有引擎回 `ok:true` 才更新选中，失败显示原因而不是假选中；打开图层面板/离开编辑器时关闭滤镜会话，脚位不再残留预设行。**鸿蒙实测**：暖阳 → 历史 `2 / 2`、`New Color Lookup Layer`，画面真实变暖（此前的“无法创建滤镜图层”根因是 `entry/libs` 里 12-07 的旧 FFI，用 OHOS clang 重建 `aarch64-unknown-linux-ohos` release 后修复）。② **面板贴底布局**：`AdaptiveWorkspace` 底部面板改为内容高度贴底、空白区透明留给画布；`inspectorHeight` 按面板内容给高度（见 6.6）；智能滤镜库参数在上、族开关固定底部、滚动区封顶 230pt；细节面板 surface 在上、11 个 kind 开关固定底部。**鸿蒙实测**：调色面板滑杆在上、光效/色彩/细节/光线矫正在下（图5）；面板贴合内容不再占半屏（图4）；slider 满宽（图6）；波浪 7 参数上滑可见「类型/边缘」；黑白 6 通道上滑可见「洋红」；整行无裁切。③ **一次拖动 12 条历史的缺陷**：Harmony 宿主把每个 slider tick 都当“编辑结束”上报，`editingChanged(false)` 清掉 coalesce 键后每 tick 新起一键，一次拖动拆成 12 步。修复：`AdjustPanel`/`DetailAdjustPanel` 结束时保留键，`FilterDragKeyBox` 增加 `tick()`，静默窗口 10s→1.5s 作为手势分隔。**实测**：鸿蒙一次拖动 → 历史 `2 / 2` 只有一条 `New Brightness/Contrast Layer`；Android 同样一条。④ **关闭历史/面板后画布全黑**：hilog 实证 ArkUI 在面板切换时把 XComponent `DetachFromMainTree`/`AttachToMainTree` 成一个**新 window**（先建新、后销毁旧）。宿主 `Attach` 只按尺寸去重（新旧 surface 都是 1320×2230），于是提前返回、Swift 从未收到新 surface；紧接着旧 surface 的销毁回调又让引擎 detach——引擎此后画在已销毁的 EGL surface 上，直到下一次编辑重建。修复落在 `editor_surface.cpp`：按 window 指针识别 surface——同窗口同尺寸才去重、同窗口改尺寸走 `harmonySurfaceDidChange`、不同窗口先 `WillDestroy` 再 `DidCreate`；`Detach` 忽略与当前窗口不同的过期销毁。Swift 侧同时加固：`restoreNavigationProxy` 始终请求一帧（面板关闭后不再依赖下一次编辑出帧），resize 与 attach 回退路径也补出帧。**实测**：调色拖动 → 打开历史 → 返回编辑器，画布正常显示不再黑屏。⑤ **鸿蒙相册导出**：`pc_android_publish_image` 改为经 `registerPublishImage` 交给 ArkTS：`showAssetsCreationDialog` 弹系统保存确认（`WRITE_IMAGEVIDEO` 是 system_basic，普通应用不能静默写），返回 URI 后 `fileIo.copyFileSync` 写沙箱 JPEG；成功接受返回 `-2`（已交给异步对话框），无 handler 返回 -1。hilog 实证 `saved to gallery: file://media/Photo/1/IMG_1796991490_000/PhotoCraft-1796991378222.jpg`（用户允许系统弹窗后）。⑥ **picker 运行时证据（鸿蒙）**：`open` → `picked document: fd=36 engine=0`；`library-select` → `picked library-select: 1 paths engine=0`；`photo` → `picked image: fd=59 engine=0`；`batch-select` → `picked batch-select: 1 paths engine=0`（素材由⑤导出到系统相册提供，证明媒体库为空是环境限制而非代码限制）；`photo-layer` → 相机页「相册」→ PhotoViewPicker → hilog `picked photo layer: .../files/picked/1796993738991-0.jpg engine=0`（复制进 app 目录后 `file.placeEmbedded` 成功）。五个请求全部有运行时闭环。⑦ **iOS 回归**：`PhotoCraftUITests` 10 个用例（滤镜预设应用/回退、调色关闭回退、工具坞、滤镜族与枚举参数、细节通道与预设、智能滤镜库、马赛克入口、面板不越界、光线矫正自动、24MP 拖动一次一步撤销）在 `PhotoCraft iPad Tests` 全绿（112.0s，0 失败，`TEST SUCCEEDED`）。⑧ **回归样本**：`Download/studio.pcraft` 只是 12-09 的 1600×1200 测试项目（7 层），用于 open/fd 与画布回归，不是产品资源；换样本应按 mtime 取 Android `files/Projects` 最新项目再推送，而不是 `find | head -1`。验证：Harmony `build-swift.sh` + `hvigorw assembleHap`、iOS `mobile/ios/build.sh` + UI 测试、Android `gradlew assembleDebug`；三端均已装新包人工截图复核。

- 2026-12-11（第三十二刀·面板手势穿透根治 + 禁用态/布局可见性，16:50–17:25）：用户给 6 张截图要求收尾。① **鸿蒙面板手势穿透（图1/图2）**：图层面板滚动、调色 slider 拖动时底图跟着平移。根因是 ArkUI 宿主把每个节点映射成 `HitTestMode.Transparent`，面板手势会穿透到下面挂画布的 `dragArea`；只在 SwiftUI 侧 `allowsHitTesting(false)` 或在 ArkTS 侧 `hitTestBehavior` 都不够（诊断日志证实 dragArea 仍 `hit=1`）。最终三处一起修：共享 `AdaptiveWorkspace` 画布命中折叠进面板状态（`layout.placement != .overlay && !showsInspector`）；`PhotoCraftDemo` 画布 `DragGesture` 加 `isEnabled: !inspectorTakesCanvas`（新增计算属性，只含 layers/adjust/transform/desktopTool/text，不含 AI/crop/move，避免误伤选区/框选/裁剪/移动这些必须在画布上拖的操作）；CrossSwift `CrossSwiftUIHost.ets` 的 `dragArea` 分支按 `snapshot.hitTesting && snapshot.enabled` 选 `Transparent`/`None`，`onTouch` 对禁用态直接 return。生成文件 `SwiftShell.ets` 由 `render-swift-shell.py` 重出。实测：拖亮度 slider +116 画布变亮、蓝方块中心仍在 x≈110 无位移；选区模式下画布拖拽画框未受影响。② **Android 禁用 icon 不可见（图3）**：`PanelTile` 禁用态 `opacity` 0.4→0.62（mid-grey 的 0.4 在深色 chrome 上接近消失）。③ **slider 宽度（图6）**：`PanelSliderRow` 的 `Slider` 加 `.frame(maxWidth: .infinity)`，CrossSwift Slider 只有 120pt 最小值、无最大值，不加会留空。④ **图4/图5 核对后未改**：现版本面板高度按 `WorkspaceLayout` 内容高度、调色/滤镜的 slider 已靠上、分类 switcher 已在底部脚位，与用户预期一致，无需改动。⑤ **Android 疑似崩溃**：logcat/tombstone 无新 photocraft 堆栈（tombstone 均为 11 月旧记录），未复现。⑥ iOS 模拟器清理到只留 `PhotoCraft SE`+`PhotoCraft iPad` 两台。验证：`build-swift.sh` EXIT 0、`hvigorw assembleHap` SUCCESS、`gradlew assembleDebug -PandroidAbis=arm64-v8a` BUILD SUCCESSFUL；Android 重装后截图 `/tmp/pc-android-adjust.png` slider 拉满、图标清晰、排列正确。改动：photocraft 共享源码 3 文件 + 生成文件 1，crossswift ArkTS host 1 文件。
- 2026-12-11（鸿蒙 picker fd 运行时验收 + 打开已有文档黑屏修复，13:18–13:35）：把长期标注"未验证"的 picker fd 回传链路做运行时闭环，并在过程中发现一个真实缺陷。① **素材准备**：系统照片选择器（`PhotoViewPicker`）只扫媒体库，推到文件系统 `Download/` 的 jpg 不会被收录，`mediatool` 无插入能力、`am broadcast` 不可用——鸿蒙模拟器媒体库为空是环境硬限制，`photo`/`library-select`/`batch-select`/`photo-layer` 四条仍需有素材的设备验收。② **`open` 路径 fd 回传端到端打通**：项目页「打开项目或文档」→ `DocumentViewPicker` → 选 `Download/studio.pcraft` → hilog `picked document: fd=37 engine=0`（`photocraftHarmonyPickedDocument` → `pc_engine_open_pcraft_fd` 成功）。选 jpg 返回 -1 是**正确语义**（open 只认 .pcraft/PSD）。取消选择器后卡片正确复位为「导入照片或项目」（`reportMultiCancelled` 修复仍有效）。③ **发现缺陷**：打开 pcraft 后标题正确（1600×1200）、引擎返回 0，但**画布全黑**；新建空白项目却显示蓝色兜底（`pc_engine_clear`）——对照证明渲染链本身健康。根因：`CanvasController.presentDocument()` 设 `needsPresent=true` 后不调度帧，依赖外部 vsync 泵消费；`requestAdjustmentPreview` 分支会自己 `schedulePresent()`，但**同步 `buildProxy` 分支不会**。Android 有 Choreographer、iOS 有 CADisplayLink，鸿蒙两者都没有 → 首次 present 永不发生 → 黑屏。④ **修复（共享源码，ADR-013 三端受益）**：`presentDocument()` 末尾无条件调 `schedulePresent()`（幂等，`guard scheduledPresent == nil`；Android/iOS 外部泵只是被提前 ~16 ms，无双重绘制）。⑤ **验证**：`build-swift.sh`（SWIFT_TOOLCHAIN_BIN 指向 6.4.2）EXIT 0、`hvigorw assembleHap` SUCCESS、重装 HAP 后同路径打开 studio.pcraft → `/tmp/pc-fixed.jpeg` 画布正常显示蓝方块/红三角/黄条；在打开的真实文档上画矩形选区 `/tmp/pc-rectfix.jpeg` 虚线框正确叠加、"选区已启用"+整行按钮齐全，无回归。⑥ **踩坑**：`uitest` 的点击是 `uiInput click <x> <y>`（`click --x` 非法）、按键是 `uiInput keyEvent Back`；dumpLayout 坐标是 1× 设备像素可直接用，截图是 500 宽渲染需 ×2.64；macOS 无 `timeout` 命令；`hilog` 必须 `hilog -x` 非阻塞导出（裸 `hilog` 会永久挂起）。
- 2026-12-11（iOS 侧选区范围复验，13:08–13:17）：给 `PhotoCraftUITests` 加 `testSelectionRangeRowRunsModifiers`，画完矩形后逐点 扩大/收缩/平滑/描边/反选/全选，断言 `范围` 滑杆存在且每次操作后选区仍在。首次在 iPhone SE 跑失败："范围"整行和前四个按钮在辅助功能树里不存在——**根因是模拟器里装的还是旧 `PhotoCraft.app`**（共享 `AIPanel.swift` 已含该行，但 app 构建产物早于该改动）。重跑 `mobile/ios/build.sh` 并 `simctl install` 后，iPhone SE（A45CA184…）与 iPad（EFBB0A39…）各跑 4 项选区/AI 用例（`testRectSelectionDrawsScopeAndOutline`、`testLassoSelectionCommitsPolygon`、新用例、`testAIFaceRowBecomesSelection`）**全绿 8/8**，截图 `/tmp/pc-ios-range2.png` 可见 范围 8px 与整行按钮。另修正两处工具用法：`-only-testing` 必须写三段全路径，短名会静默执行 0 条；`ai-photo`/`ai-region` 与 `adjust-photo` 一样依赖容器内 `Documents/test-face.jpg`，每台模拟器安装后都要补种。
- 2026-12-11（阶段⑤·鸿蒙默认页退役，13:00–13:10）：`EntryAbility.onWindowStageCreate` 不再按 `--ps shell true` 分支选页，默认 `loadContent('pages/SwiftShell')`；`main_pages.json` 只留 SwiftShell，`pages/Index.ets` / `FilterCatalog.ets` / `AdjustCatalog.ets` git rm 删除（历史引用保留在旧变更记录里）。旧参数仍可传，但已成 no-op。C++ `editor_surface.cpp` 的 `pc_engine_attach` 兜底未删（spike/probe 仍可能用裸宿主），但产品默认路径不再触发。**运行时证据（无 `shell` 参数启动）**：hilog `Push page info ... pageUrl: pages.SwiftShell`、`CROSSSWIFT_HARMONY mounted surface=0`、`canvas 1320×2230 forwarded to Swift surface 1`，全程无 `attached=1`；截图 `/tmp/pc-i0.jpeg` 是共享树图库页（图库/相机/项目三标签），`/tmp/pc-i1.jpeg` 是新建项目后的编辑器，`/tmp/pc-i2.jpeg` 矩形拖拽出虚线选区 + 「选区已启用 范围 8px」+ 扩大/收缩/平滑/描边/反选/全选整行，`/tmp/pc-i3.jpeg` 保留选区后开滤镜仍见虚线框与顶部「选区已启用 清除」。HAP `hvigorw assembleHap -p product=default` BUILD SUCCESSFUL。
- 2026-12-11（Android 画布路径描边与 AI 检测框修复，09:52–10:30）：追掉上一轮记为"遗留阻塞"的 Android 画布画选区问题，并在过程中发现第二个同类缺陷。**结论先行：根因不在 hit-test，而在渲染**——① 上一轮把 `mainContent.allowsHitTesting` 的条件写反了（`!(showAI && selectionMethod != "ai")`，即"要画选区时反而不给画布命中"）；两个非 Apple 宿主把 `hitTesting` 折进节点的 `enabled`，`dragArea` 因 `enabled=false` 直接不接手势。改为 `!(showAI && selectionMethod == "ai")`（检测模式仍惰性），Android 上矩形拖拽立刻可用。② 命中修好后选区**轮廓仍不显示**：Kotlin 侧临时日志显示两笔 `Path.stroke` 到达 Compose 时 `kind=shape` 且 `w/h` 等于整个画布——`AndroidHost` 把所有 `.shape` 一律编码成圆角矩形，`pathBuilder` 里的几何被丢掉，只剩"沿整帧描边"。修复落在 crossswift（ADR-013：缺什么改 CrossSwift）：`.shape` 且 `pathBuilder != nil && !isBoxShape` 时改走 `vector` 编码（`resolvedVectorBounds` + 一层的 `commands/fill/stroke/strokeWidth`），并把 `props.dash` 透传为 `EncodedVectorLayer.dash`、Kotlin 侧用 `PathEffect.dashPathEffect` 落实虚线（此前 dash 在 Android 完全没有实现）。commit `34f29f5`。③ 顺带发现 **AI 检测框在共享源码里永远画不出来**：`aiBoxes` 有值，但 `aiTransform` 只声明、从未赋值（iOS 基准是让覆盖层自己 `onAppear` 读 `pc_engine_view_transform`）。把 `AIBoxOverlay`/`AIPoseOverlay` 改成自读变换，显示条件对齐 iOS（`!showAI`、无人脸框时 `!selectionActive`、`!cropMode`），删除死状态 `aiTransform` 与其状态行分支。**实测证据**：Android 拖拽后 `/tmp/pc-c1.png` 出现虚线矩形且位置与手指一致（此前只有裁剪能拖、选区拖不动）；拖拽中 `/tmp/pc-c2.png` 实时轮廓跟随；关闭面板后 `/tmp/pc-e3.png` 出现绿色人脸框。鸿蒙回归 `/tmp/pc-h3.jpeg` 虚线矩形 + "选区已启用" + 对勾变橙无回归。构建：`build-swift.sh`（鸿蒙）EXIT 0、`hvigorw assembleHap` BUILD SUCCESSFUL、`gradlew assembleDebug --no-daemon -PandroidAbis=arm64-v8a` BUILD SUCCESSFUL。**补齐的一处对齐**：选区的虚线轮廓原本只在 `showAI && method != "ai"` 时绘制，保留选区后开滤镜/调色就看不见范围了；iOS 基准是 `selectionActive || 拖拽中` 且非裁剪模式即绘制，共享源码已对齐（实测 Android `/tmp/pc-g1.png`、鸿蒙 `/tmp/pc-h7.jpeg` 均在滤镜面板打开时保留虚线框 + 「选区已启用 清除」标签）。**已知剩余**：lasso 已在 Android 实测（`/tmp/pc-f1.png`），"只作用于选区"已在 Android 用 30px 高斯模糊验证（模糊只出现在套索区域，`/tmp/pc-f4.png`）；未做的仍是 picker fd 运行时、`设为选区` 之后的"只作用于选区"链路未验；`_ = pc_ui_bridge_request` 的 5 个 picker 运行时仍只 `library-select` 有证据。
- 2026-12-10（三端选区面板对齐 + 画选区移植，18:00–18:37）：用户要求"对标 iOS，把 Android/鸿蒙 UI 统一，都检查一下看还有啥问题"。逐面板深入验收（上一轮只抽样了工具坞/滤镜/调色/历史）：文字面板（iOS `/tmp/pc-ios-text-panel.png` vs 鸿蒙 `/tmp/pc-htext2.jpeg`）、消除面板（`/tmp/pc-hremove.jpeg`）、图层面板（`/tmp/pc-ios-layers.png`）均一致；**发现一处真实差异**——选区面板：iOS（`/tmp/pc-ios-selection-panel.png`）底部有「✕ 智能/矩形/套索 ✓」方法行 + 画布手绘选区，鸿蒙/共享源码（`/tmp/pc-hsel.jpeg`）只有人脸/姿态检测页、工具坞直接盖在下面。根因经代码对比确认：iOS 基准是独立的 `mobile/ios/Sources/PhotoCraftIOSDemo.swift`（`ContentView`），Android/鸿蒙吃共享 `mobile/Sources/PhotoCraftMobile/PhotoCraftDemo.swift`；共享源码的 `isEditSession`/`footEntries`/`footEntrySelection`/`selectFootEntry` 缺 `showAI` 分支、`AIPanel` 调用没传 `selectionMethod`/`feather`/`hasSelection` + 回调，但 `SelectionPanel`(AIPanel.swift) 三态 UI、`ViewTransform.documentRect`、`executeFull` 命令封装都在。**修复（只改共享源码，不动 iOS）**：在 `PhotoCraftDemo.swift` 加选区方法/拖拽状态、`DrawnSelectionShape` + `SelectionOutlineView`（蚂蚁线轮廓）、`commitDrawnSelection`/`runSelectionCommand`/`runSelectionOp`/`applyFeatherToSelection`/`refreshSelectionState`、`ViewTransform.viewPoint/viewRect/documentPoint`、画布 DragGesture 的 rect/lasso 分支、foot 四处 + AIPanel 接线、`selectGroup(.selection)` 重置方法为 ai。**验证**：`build-swift.sh` 交叉编译 EXIT 0（修过一处 `Path(ellipseIn:)` 在 CrossSwift 子集签名不符）；`hvigorw assembleHap` BUILD SUCCESSFUL；`gradlew assembleDebug --no-daemon` BUILD SUCCESSFUL（注：daemon 会缓存旧环境，导致 `cargo ndk` 报 "No Android NDK"，须停 daemon + 当次传 `ANDROID_NDK_HOME`/`SWIFT_TOOLCHAIN_BIN`）。**鸿蒙端到端打通**：方法行 `/tmp/pc-sel-fixed.jpeg`、矩形切换 `/tmp/pc-rect.jpeg`、画布拖出虚线轮廓 + "选区已启用" + 反选/全选/羽化当前/清除选区 + 对勾变橙 `/tmp/pc-rect-drawn.jpeg`（复验 `/tmp/pc-hfinal.jpeg`）。**Android 部分打通**：方法行 `/tmp/pc-android-sel2.png` 与矩形切换 `/tmp/pc-android-rect2.png` 正常（非假可点），但**画布拖拽画选区未打通**——已试 4 种 hit-testing 修法（mainContent `allowsHitTesting` 条件、Spacer/背景 `allowsHitTesting(false)`、结构性 sheet 重构成 bottom-aligned）均无效；对照裁剪框拖拽在 Android 是正常的（`/tmp/pc-android-cropdrag.png`），说明画布手势链本身工作、问题在 AI sheet 覆盖层的 CrossSwift/Android 命中机制。按规则停止试错，**如实记为遗留阻塞**：Android 上 rect/lasso 的画布拖拽需在 crossswift 侧定位 sheet 覆盖层的 hit-test 行为（ADR-013 能力缺口在 CrossSwift 修），本轮未改 crossswift。本轮改动全在 `PhotoCraftDemo.swift`（约 386 行）+ 6.3 节文档，**未 git commit**；此前 5 改 1 新增的未提交改动全部保留。
- 2026-12-10（四端 UI 一致化盘点，17:15–17:27，只读验收未改产品代码）：用户要求拉起 iPhone SE / iPad / Android / 鸿蒙四端做 UI 一致化（只有 iPad 是 pad 尺寸，其余手机尺寸）。新建 `PhotoCraft SE`（iPhone SE 3rd，A45CA184…）与 `PhotoCraft iPad`（iPad A16，EFBB0A39…）两台 iOS 18.5 模拟器并 boot；Android `Pixel_10`（emulator-5556）启动、装 12:19 的 APK；鸿蒙模拟器 GUI 实例卡住（`hdc` 无 5555 监听），停旧进程后以 `-noWindow` 重启恢复。四端装/启应用到 studio 编辑页（iOS `PC_UI_ACTION=studio`、Android 点图库照片、鸿蒙 `--ps shell true` → 项目 → 新建项目）。**逐屏实证三端 UI 高度一致**：① 编辑器壳——顶部「‹ PhotoCraft / 1600×1200 / 撤销 / 重做 / 图层 / 历史 / 完成」，底部工具坞 10 项横滚，可用项（滤镜/编辑/选区/调色/消除/文字）与灰显项（贴纸/边框/涂鸦）三端相同；Android dumpLayout 证实 10 个 tile 全渲染（后 3 项灰显、横滚区外），此前截图「只显示 6 项」是灰显+裁切假象，非功能缺失。② 滤镜面板——族横滚（模糊/锐化/杂色/像素化/风格化/扭曲/其它）、族内瓦片（高斯模糊/平均/模糊/进一步模糊/方框模糊/动感模糊/径向模糊）、半径滑杆 4.0、脚位 ✕/滤镜库/校正/自动/透视，iOS（`/tmp/pc-ios-filter.png`）/Android（`/tmp/pc-android-filter.png`）/鸿蒙（`/tmp/pc-harmony-filter.jpeg`）三端一致。③ 调色面板——亮度滑杆、亮度/对比度/曝光/补光、脚位 ✕/光效/色彩/细节/光线矫正/✓，iOS（`/tmp/pc-ios-adjust.png`）/鸿蒙（`/tmp/pc-harmony-adjust2.jpeg`）一致。④ iPad（pad 尺寸）滤镜面板同为底部抽屉但更宽、瓦片显示到「表面模糊」，工具坞含马赛克（`/tmp/pc-ios-pad-filter.png`），符合 6.6 空间规则与 pad/phone 差异。**结论**：三端共用同一份 SwiftUI 源码的 UI 一致化在编辑器壳、工具坞、滤镜、调色这些核心屏已达成，未发现需修复的可见不一致；本轮为只读验收，未改产品代码、未 commit。剩余：逐面板（历史/31 滤镜逐族/28 调色逐项/选区/消除/马赛克）穷举对齐尚未逐一截图，选中照片后的引擎像素与 fd 回传仍未实测（模拟器图库无素材）；鸿蒙默认页仍是手写 ArkUI `Index.ets`，只有 `--ps shell true` 走共享树，默认页退役是阶段⑤后续。
- 2026-12-10（自动化·阶段④缺口 4 运行时验收 + 取消缺陷修复，17:06–17:12）：磁盘恢复（64Gi 空闲）后重启 `Pura 90` 模拟器成功，`hdc -t 127.0.0.1:5555` 可用；安装 13:26 的 HAP，启动共享树并点「导入照片或项目」，hilog 实证 `host request 'library-select' dispatched to the Harmony picker`（17:06:30.345 / 17:09:55.923），系统照片选择器真实弹出（`/tmp/pc-picker-1706.jpeg`），派发链端到端打通。**发现并修复缺陷**：图库为空时取消选择器，卡片永久停在「正在导入…」（`/tmp/pc-after-picker-1706.jpeg`）——Android `PhotoCraftActivity.kt` 取消时会回传空 `paths` 让 Swift 清 `library.importing`，鸿蒙只记日志不回传，`.disabled(importing)` 把控件锁死。`EntryAbility.ets` 新增 `reportMultiCancelled`，空 URI 和异常两条取消路径都经既有 `pickedBatch({paths:[],library:...})` 回传（不新增 C ABI）。`hvigorw assembleHap` BUILD SUCCESSFUL（3 s 41 ms），重装后同路径取消 → `dumpLayout` 文本复位为「导入照片或项目」，截图 `/tmp/pc-cancel-fixed.jpeg` 确认。`harmony-bridge-audit.sh` 仍 5/5 exit 0。**未验证**：模拟器图库无素材，选中照片后的 fd / app-owned paths 回传未实测；5 个请求中只有 `library-select` 有运行时派发证据，`open`/`photo`/`batch-select`/`photo-layer` 仍只有静态门禁。阶段⑤逐面板截图对齐未开始。工作树含此前未提交的 picker 桥 5 文件 + 本轮 EntryAbility 修改，**未 git commit**。
- 2026-12-10（自动化·运行时阻塞根因定位，13:31）：追查 picker 桥为何无法做 hilog/截图验收，读 `~/.Huawei/Emulator/deployed/Pura 90/Log/Emulator.log` 找到确切原因——13:10 起反复出现 `[CheckRuntimeEnv.cpp(RunCheck:176)] "No enough space to start Emulator"`，随后 crash_server 记录 `KillEmulator 81979`。即**模拟器因磁盘空间不足被自身拒绝启动**（`/Users/admin` 仅剩 11Gi，98% 占用），并非单纯"hdc server/实例链路失联"；端口 5555 无人监听是实例没起来的结果而非原因。之前两条记录里的"链路失联"表述据此修正。重启尝试（`-start "Pura 90"`，`-hdcPort` 超出 10000–16555 曾被拒）均被同一空间检查挡回。**绕法**：需先释放 ≥ 若干 GiB 磁盘（模拟器自报空间不足，阈值未知），再 `-stop "Pura 90"` 清残留锁后 `-start "Pura 90"`；本会话遵守 personal-file 安全规则，不自行清理个人目录，留给用户处理。复跑门禁仍 emitted 5 / answered 5 / exit 0，工作树仅限本轮相关文件、未 commit。
- 2026-12-10（阶段④缺口 4 picker 桥收口，13:26–13:27）：接上共享树全部 5 个字面 `pc_ui_bridge_request` 请求。`open` 用 `DocumentViewPicker`、`photo`/`photo-layer` 与两个多选请求用 `PhotoViewPicker`；单选项目/图片直接把 URI 的 fd 交给引擎（`pc_engine_open_pcraft_fd`/`pc_engine_import_fd` 均复制 fd），多选与 photo-layer 先把字节复制进 app 自有 `files/picked` 再回传普通路径，保持与 Android scoped picker 相同的结果形状。Swift 新增 4 个 `PHOTOCRAFT_HARMONY` 守卫的 cdecl（PickedDocument/PickedImage/PickedBatch/PickedPhotoLayer），共用 `finishHostPickedDocument` 与全局导航状态；`photo-layer` 走 `file.placeEmbedded` 只加图层不换文档。native 新增 `registerUiRequest`/`pickedDocumentFd`/`pickedImageFd`/`pickedBatch`/`pickedPhotoLayer` NAPI，未列出的请求仍返回 -1+WARN，不伪造成功。**验证证据**：`harmony-bridge-audit.sh` emitted 5 / answered 5 / exit 0；OHOS NDK clang `-fsyntax-only` PASS；`build-swift.sh`（Swift 6.4.2 + musl SDK）编译通过且 4 个 cdecl 均为 T；`llvm-objdump -d libentry.so` 见 4 个真实 `bl` 调用点；`hvigorw assembleHap` BUILD SUCCESSFUL。**未完成**：设备 127.0.0.1:5555 自 13:00 起失联（hdc server 重启、实例重启均失败，无监听端口），本轮无 hilog / 截图 / dumpLayout 运行时证据，不能声称端到端打通。相机/导出/AI/中文 IME 的 C ABI 仍沿用同一模式待后续补齐；USB 在移动端无产品对接（仅 macOS 诊断工具与 iOS ImageCaptureCore tether，`mobile/tether/README.md` 明写 "No USB link yet"）；Wi-Fi 仅在 iOS 的 PTP/IP tether 与共享 `CameraPanel` 可用，鸿蒙产物无 tether 符号、无相机 UI 入口。
- 2026-12-10（自动化·阶段④缺口 4 审计 + 门禁，未改并行会话占用文件）：读进度确认阶段①②③完成、阶段④画布（缺口 3）已端到端验证；下一未完成项=缺口 4 平台服务 C ABI。并行会话 12:51–12:54 已写 picker 桥 4 文件并保持未提交，本轮不碰它们。独立实证：① `llvm-nm` 在 `libentry.so` 确认 `pc_ui_bridge_request` 由裸 `return -1` 改为真实 NAPI 分派（`RegisterUiRequest`/`PickedDocumentFd`/`PickedImageFd` 均 `T`），Swift 侧 `photocraftHarmonyPickedDocument`/`PickedImage` 为 `T`；② 共享源码字面请求名 5 个（`open`/`photo`/`library-select`/`batch-select`/`photo-layer`），产品 ArkTS 仅分派 `open`/`photo`——3 个 unanswered 的调用返回值被丢弃，是假可点控件。新增 `mobile/tools/harmony-bridge-audit.sh`（对齐 `harmony-symbol-audit.sh` 风格的常驻门禁，`bash -n` 通过、实测 exit 1 列出缺口）。**阻塞**：设备 127.0.0.1:5555 本轮失联（12:59 并行会话的 `hdc install` 挂住后 hdc 目标为空；`tconn`/重启 server 均未恢复），无法截图/hilog 端到端验收；文件被并行会话占用，按"不丢改动"未改产品代码、未 commit。剩余：接上三条 picker 请求或灰显对应控件 → 设备恢复后跑门禁至 exit 0 + 模拟器点「导入照片或项目」验证 fd 桥 → 之后进阶段⑤逐面板截图对齐。
- 2026-12-10（自动化旁证·阶段④独立验证，未改产品代码）：并行会话 12:25 提交 `ff84f9c5e3` 收口阶段④画布接线（第二十七刀），本轮独立验证（非复述）：① `llvm-nm` 在重编的 `PhotoCraftMobile.o` 确认新增 `photocraftHarmonySurfaceToken` 为 `T` 符号，`SwiftUIHarmony.o` 的 4 个 `harmonySurface*` C ABI 均为 `T`，Android-only 符号泄漏检查为空；② OHOS NDK clang 对改后的 `editor_surface.cpp`/`harmony_app_host.cpp` 做 `-fsyntax-only --target=aarch64-linux-ohos` 均通过；③ `llvm-objdump -d libentry.so` 见 `Attach` 中 `bl harmonySurfaceDidCreate/DidChange`、`Detach` 中 `bl harmonySurfaceWillDestroy` 的真实调用点（非仅导出符号）；④ 模拟器 hilog 同时出现 `canvas 1320×2230 forwarded to Swift surface 1`（12:22:43，共享页）与 `canvas 1320×2622 attached=1`（12:24:35，默认 ArkUI 页），证明双路径共存、无回归；⑤ `snapshot_display` 截图 `/tmp/pc-stage4-verify.jpeg` 为共享树图库页。**结论**：阶段④画布部分（缺口 3）已端到端打通。**剩余**：缺口 4 平台服务 C ABI——`pc_ui_bridge_request`/`pc_android_publish_image` 仍返回 -1 并 WARN（UI 按不可用处理，不伪成功）；`harmonySurfaceRenderFrame` 尚未被 native/ArkTS 周期调用（compare/调整预览轮询未驱动）。**协调**：并行会话全程占用 stage④ 文件，本轮只做只读验证 + 文档缺口更新，未改产品代码、未 commit。

- 2026-12-10（第二十七刀·画布归属与命令闸门）：① **surface 归属**：`editor_surface.cpp` 的 XComponent 回调在共享树已挂载时转发给 CrossSwift 的 4 个 C ABI（`HarmonyAppHostMounted()` 判定），`CanvasController` 成为唯一 owner；默认 ArkUI 页保持 C++ 自绘，日志分别出现 `forwarded to Swift surface 1` / `attached=1`。鸿蒙模拟器实测：共享页新建 1600×1200 文档正常出图，点「去色」蓝色画布变灰、无报错；默认页无回归。② **像素命令闸门**：`DesktopToolPanel` 新增 `activeLayerKind`，校正 5 项、透视 2 项、消除 1 项在非像素层灰置；`Index.ets` 的「自动消除」同步。iOS 新增用例 `testPixelCommandsDisabledOnGroupLayer`（Scene 组灰置 / Background 可用），Android 与鸿蒙实测光栅层可用。③ 三端重编：iOS 8+2 条用例通过，Android APK / 鸿蒙 HAP 重装验证。

- 2026-12-10（第二十六刀·面板文案与布局收口，三端一份）：按用户截图修四件事。① **文字面板与其它面板同壳**：它此前是独立浮层卡片（自带「文字」标题、「收起」、一句说明），body 也没走 `.editorPanel()`；现在并入 inspector（`EditorInspector.text`），与 滤镜/校正 同一槽位、同一内边距，脚部只有 ✕。② **删冗余文案**：`作用于当前像素图层，一步可撤销`、`点瓦片添加：X`、`为照片添加标题或说明文字`、`按画面直方图自动校正`、`已应用X`、`X · 可再编辑`、`已消除并新建图层`、`已透视矫正`、`选择一个调整层…` 全部删除；成功沉默，只有拒绝才出一行。`Index.ets` 同类文案同步删除。③ **校正瓦片单行**：原来两个固定 `HStack` 手排 2+3，窄屏被压成两行；新增 `PanelStrip`（横滚 HStack）作为同层级瓦片的唯一容器，校正 5 项、透视 2 项、滤镜族/族内滤镜、文字颜色/对齐全部改用它，规则写进 6.6。④ **修「已智能对象」误报**：`commitFilter` 曾把 `filter.convertForSmartFilters` 当硬前置，图层已是智能对象时引擎返回 `Disabled`，UI 报「无法转换为智能对象：command \`filter.convertForSmartFilters\` is not available right now: the layer is already a smart object」并**把命令 id 泄给用户**。改为转换尽力而为（失败也继续加滤镜，由加滤镜的结果决定成败），并加 `humanError(_:)` 剥掉 `command \`id\` is not available right now: ` 包装。⑤ **iOS 与共享实现合一**：iOS 侧原有一份更完整的文字面板（字号/颜色/对齐），Android/鸿蒙只有探针版；把完整版提取为共享 `TextPanel.swift`，iOS 删除本地副本、`pcTextSwatches`/`pcTextAligns`/`commitText`，改点面板内的「创建文字图层」。⑥ **实测**：iOS 模拟器（iPhone 16 Pro / 18.5）滤镜库、校正、文字三屏截图；鸿蒙模拟器（127.0.0.1:5555）同样三屏 + 「新面板实例 + 层已智能对象」复现路径点高斯模糊不再报错。**鸿蒙实测抓到一个缺陷**：文字面板在 200pt inspector 里把输入框和创建按钮裁掉——`inspectorHeight` 改为 `文字 → 340`。⑦ **测试**：依赖已删除文案的 iOS UI 用例改为断言真实结果（图层列表出现 `阈值`/`黑白`/`照片滤镜`；成功时 `desktop.status`/`detail.status`/`adjust.lightfix.status` 不出现），文字用例改点 `text.create`。改这里时抓出一个**假通过**：`studio.pcraft` 的活动层是 `Scene` 组，`testDesktopToolTabsAndCorrection` 原来断言 `status.label.contains("去色")`，而实际拒绝文案「去色失败：active layer is a Group layer…」里也含「去色」——这条用例一直靠失败信息通过。现在用例先经「图层」选中夹具里唯一的栅格层 `Background` 再校正，拒绝文案也翻译成「请选择一个像素图层」。8 条受影响用例全绿（`testTextPanelCreatesNamedLayer`、`testDesktopToolTabsAndCorrection`、`testCorrectionTilesApplyShadowsReplaceAndMatch`、`testSmartFilterLibraryCreatesAndEdits`、`testFilterFamiliesAndEnumParams`、`testDetailThresholdDragIsOneUndoableLayer`、`testDetailChannelsAndPresetsCreateLayers`、`testLightFixAutoActionApplies`）。
- 2026-12-10（自动化旁证·阶段③独立核验 + 阶段④交接审计；未改产品代码）：并行会话于 11:06 提交 `801d0dbdd4` 收口阶段③，本轮独立验证（非复述文档）：`hilog` 显示 `pages.SwiftShell` 路由与首帧完成，`snapshot_display`（`/tmp/pc-stage4-current.jpeg`）为共享源码"项目"页（三标签、项目选中），`uitest dumpLayout`（`/tmp/pc-stage4-layout.json`）含 146 文本节点 / 10 个 `swift-` 节点 ID——共享树确在产品 HAP 上渲染。阶段④（H3 画布）精确缺口：`SwiftShell.ets` 的 `renderNativeSurface()` 把 XComponent 绑到 `libraryname: 'entry'`，`editor_surface.cpp::Attach()` 直接 `pc_engine_attach/create/present`，但产品 native 全仓**未调用** crossswift 导出的 `harmonySurfaceDidCreate/DidChange/WillDestroy/RenderFrame` C ABI，共享 `CanvasController`（`AndroidNativeSurfaceDelegate`，鸿蒙下 typealias 到 Harmony 版）注册的 token 没有从 ArkTS `nativeSurface` 节点（probe 用 `snapshot.intValue`）经 NAPI 传给 surface 回调——画布像素能出，但与 SwiftUI 侧 delegate 状态未接通。阻塞：并行会话 11:02–11:08 正实时改 `harmony_app_host.cpp`/`HarmonyHostBridge.swift` 并重编 object，同时写会互相覆盖，故本轮只读核验+交接，未动阶段④代码、未 commit。下一轮从 token 接线入手并在模拟器验收真实引擎像素。

- 2026-12-10（第二十五刀·阶段③收口，HAP 端到端渲染共享树）：把共享 SwiftUI 树从"能编译、有挂载 ABI"推进到"装进 HAP 并在模拟器上渲染、可交互"。① **Swift 侧**：新增 `mobile/harmony/build-swift.sh`，用 6.4.2 静态 musl SDK 编 `SwiftUIRuntime`/`Combine`/`SwiftUIHarmony`/`SwiftUI`/`PhotoCraftMobile` 五个模块为 object（复用 probe 已解压的 SDK，避免第二份 400MB），`-swift-version 5` 对齐两包 `swift-tools-version:5.9` 的语言模式，`-D PHOTOCRAFT_HARMONY` 打开共享源码里的产品挂载入口；脚本末尾检查 object 里不得出现 Android-only 符号。② **Native 侧**：新增 `harmony_app_host.cpp`，把 9 个宿主函数（`mountApp/mountSurface/resizeApp/resizeSurface/setColorScheme/appEvent/surfaceEvent/unmountApp/unmountSurface`）注册进 `libentry.so` 既有的 N-API 模块（同名模块只能有一个），并提供 `harmony_measure_text` 与 `setAppDataDir`；`CMakeLists.txt` 把五个 `.o` 直链进 `entry`（`-Wl,--no-undefined`：缺符号必须构建期失败，而不是运行期白屏）。③ **ArkTS 侧**：`tools/render-swift-shell.py` 按 CrossSwift `HarmonyBuilder` 的同一套替换把 `Sources/SwiftUIHarmony/ArkTS/CrossSwiftUIHost.ets` 生成为 `pages/SwiftShell.ets`（`libentry.so`、XComponent 库 `entry`），`EntryAbility` 以 `--ps shell true` 路由，默认仍是 ArkUI 编辑页。④ **实测**（模拟器 127.0.0.1:5555）：`aa start --ps shell true` 后 52ms 收到首棵树，屏幕是共享源码的图库页（图库/导入照片或项目/从照片开始/三标签），点"项目"切到项目页、点"图库"切回，点导入卡触发 `pc_ui_bridge_request("library-select")`——事件、状态、重绘三条链路都通。HAP 56.5MB → 122MB（+65MB，Swift 静态运行时进 `libentry.so`；未 strip 208MB / strip 后 68MB）；进程 RSS 205MB（ArkUI 页）→ 185MB（Swift 页）；`Initialize: pages/*` 到首帧：ArkUI 173ms、Swift 页 26ms（首帧）+52ms（树到手）。⑤ **关键缺陷（已修）**：首棵树能上屏，但之后任何状态变化都不重绘——点击 action 确实执行（`tap 58 action ran`），没有任何新树。根因是 Swift 主队列跑在 N-API 的 uv loop 上，**必须由 Ability 把 context 接上去**（`nativeapi::ohos::AttachContext`）才会泵；probe 的 `EntryAbility` 一直调 `attachNativeAPI`，产品端没有。补 `attachNativeAPI/detachNativeAPI` 导出与 `EntryAbility.onCreate` 调用后，标签切换立即生效。这条只有"点一下看屏幕"能发现：日志、节点树、无异常都正常。⑥ **未做**：画布 `nativeSurface`→XComponent 接管（H3）、`pc_ui_bridge_request`/`pc_android_publish_image` 的真实实现（H6，现返回 -1 并 WARN，UI 按"不可用"处理，不伪造成功）、非 0 surface。改动：harmony 新增 3 文件（build-swift.sh、harmony_app_host.cpp、tools/render-swift-shell.py）+ 生成页，共享源码补 `attachNativeAPI` 通路与事件码 10–19，`mobile/.gitignore` 忽略 `.swift/`。

- 2026-12-10（第二十四刀·阶段③ Swift 挂载入口，端到端未打通）：把"共享源码能在鸿蒙上编译"推进到"共享视图树有可调用的鸿蒙挂载 ABI"。① `mobile/Package.swift` 增 `buildForHarmony`/`PHOTOCRAFT_HARMONY` 编译定义，仅 `CROSS_SWIFTUI_HARMONY=1` 生效；② `PhotoCraftDemo.swift` 增 `photocraftHarmonyCreate(rootPath:)` cdecl，构造与 iOS/Android 同一个 `PhotoCraftDemoView` 并 `HarmonySurfaceHost.retain`；**关键修正**：初版把它嵌在 `#if os(Android)` 块内，Musl 目标下被编掉、`nm` 无符号——移到块外后才导出；③ 新增 `HarmonyHostBridge.swift`：`photocraftHarmonyConfigure` 安装 `HarmonyHost.activeHostMountHandler`（`HarmonyBackend` + `Renderer` + `LayoutEngine`），`Resize`/`Event`/`Unmount` 补齐生命周期，事件码与 probe 一致但实现全在产品仓库。证据：三次 Harmony 交叉编译编译阶段均通过（链接仍是已知 static musl libc++ 非 PIC，产品端走 object 直链）；`nm` 在 `PhotoCraftDemo.o`、`HarmonyHostBridge.o` 及 `/tmp/libPhotoCraftMobile-harmony-stage3.a` 上确认 `photocraftHarmonyCreate/Configure/Resize/Event/Unmount` 5 个 `T` 符号；`HarmonySurface*` 4 个 C ABI 仍由 crossswift 导出。剩余：产品 `mobile/harmony` 的 NAPI 模块（含 `harmony_measure_text`）、ArkTS JSON 树渲染组件、XComponent surface 回调接线，阶段③尚未端到端打通。未自行 commit；并行会话已于 01:14 提交 56aabaea3b（含本轮前两项改动）。

- 2026-12-10（第二十三刀·链接边界收口 + 组件闸门）：把"编译通过"推进到"链接契约可核对"，并在鸿蒙上对齐/验证了面板组件。① **链接边界**：`PhotoCraftDemo.swift` 的 30 个 Android JNI 入口（`Java_dev_photocraft_mobile_PhotoCraftActivity_*`，2491 行起至文件末）此前无平台守卫，它们引用的 `pc_jni_ai_*`/`photocraft_jstring_*` 只有 Android 的 `ai_jni.cpp` 实现，鸿蒙侧永远不会提供——整段加 `#if os(Android)`；共享 UI 里三处直呼 JNI 的 AI 落盘（`applyMask`/`applySelection`/`applyRegion`）改为经平台接缝 `platformApplyMask/Selection/RegionSelection`（Android 转调 JNI，其他平台返回 -1，面板照旧用 `aiAvailable` 灰置按钮，不伪造成功）。② **符号实测**（`mobile/.build/.../PhotoCraftMobile-t.build`，23 个共享 .o）：Android-only 未定义符号 **11 → 0**；剩余 38 个 `pc_*` 中引擎 FFI 提供 **36**，仅 **2** 个仍需鸿蒙 native 模块实现：`pc_android_publish_image`（成品入相册）、`pc_ui_bridge_request`（宿主请求：取图/分享/系统弹窗）。`pc_ime_log` 已无引用，不必实现。③ **新增 `mobile/tools/harmony-symbol-audit.sh`**：把上述清单固化为可重跑的门禁——引擎库里没有、又不在"待实现宿主服务"清单里的符号即 FAIL，Android-only 符号泄漏即 FAIL，当前输出 38/36/2、exit 0。④ 修 `mobile/Package.swift` 缺 `import Foundation`（`ProcessInfo` 读环境变量），否则 manifest 编不过、`--product PhotoCraftMobile` 根本没机会跑。⑤ 验证编译：`CROSS_SWIFTUI_HARMONY=1 swift build --swift-sdk swift-6.4.2-RELEASE_static-linux-0.1.0 --triple aarch64-swift-linux-musl --disable-sandbox --product PhotoCraftMobile` 编译阶段通过，链接仍报 static musl libc++ 非 PIC（已知，产品端走 CMake object 直链）。结论：阶段③的前置条件（对象侧符号自洽）已满足，剩下的是 CMake/Host 集成本身。改动：photocraft 共享源码平台守卫 + 平台接缝、Package.swift、新增审计脚本；未提交。

- 2026-12-10（第二十二刀·共享源码编译通过，阶段②③地基闭环）：按"缺什么改 CrossSwift"，把 6 类 Android-only 符号在 Harmony 侧补齐，**同一份 PhotoCraftMobile SwiftUI 源码零平台分支编译通过**。① CrossSwift 新增 `Sources/SwiftUIHarmony/HarmonySurfaceCompat.swift`：`HarmonyNativeSurfaceDelegate`/`HarmonyNativeSurfaceRegistry`（API 形状对齐 SwiftUIAndroid），`typealias AndroidNativeSurface/Delegate/Registry` 指向 Harmony 版，`HarmonySurfaceHost.retain(root:)` 桥到 `HarmonyHost.mountRootView`（`typealias AndroidHost`），并导出 4 个 C ABI `harmonySurfaceDidCreate/DidChange/WillDestroy/RenderFrame` 供 native XComponent 驱动 delegate。② 共享源码仅一处改动：`PhotoCraftDemo.swift` 去掉 `pc_ime_log`/`pc_ui_bridge_request` 的 `#if os(Android)` 声明守卫（改为无条件 ` @_silgen_name` 声明，实现由各平台 native 模块提供——Android ai_jni.cpp，Harmony 待产品端补）。③ 验证：`CROSS_SWIFTUI_HARMONY=1 swift build --swift-sdk ... --triple aarch64-swift-linux-musl --product SwiftUI` 与 `--product PhotoCraftMobile` 的**编译阶段全部通过**（23 个共享源码 .o + 122 个 CrossSwift .o，含 HarmonySurfaceCompat.o）；SwiftPM 的 `libPhotoCraftMobile.so` 链接因 static musl libc++ 非 PIC 报 `R_AARCH64_* cannot be used ... recompile with -fPIC`——这是 dynamic product 与静态 SDK 的已知不兼容，**产品端按 probe 已验证的路径由 CMake 链 object（不走 SwiftPM .so）即可**；用 llvm-ar 把 23 个共享源码 .o 打成 `/tmp/libPhotoCraftMobile-harmony.a`（8.4MB）成功，证明 object 产物可用。结论：阶段①②（Swift 编译链 + 编译层平台符号）完成；阶段③剩余为产品端 CMake 集成 + Host 挂载，阶段④为画布/文件桥产品化，阶段⑤逐面板替换+UI 验收。改动：crossswift 新增 1 文件，photocraft 共享源码改 1 处守卫；未提交。
- 2026-12-09（第二十一刀·地基打通 + 缺口实测）：把 6.3 的实施步骤① 真正跑通，并用真实编译把缺口从"推测"变成"精确清单"。① **Harmony Swift SDK 已安装**：用 6.4.2 工具链 `swift sdk install` 安装已缓存的 `swift-6.4.2-RELEASE_static-linux-0.1.0.artifactbundle.tar.gz`（272MB，probe/.build 内），`swift sdk list` 现含 `swift-6.4.2-RELEASE_static-linux-0.1.0`。注意该 bundle 解压目录缺 info.json、不能直接 install，必须用原始 tar.gz；SwiftPM 用 `--swift-sdk swift-6.4.2-RELEASE_static-linux-0.1.0`（README 写的 `-sdk ohos` 是 CrossXcodeBuild 别名），且须 `--triple aarch64-swift-linux-musl --disable-sandbox`（后者规避 manifest 的 sandbox_apply 拒绝）。② **SwiftUI 兼容层跨编译通过**：`CROSS_SWIFTUI_HARMONY=1 swift build --swift-sdk ... --triple ... --product SwiftUI` 完整编过（SwiftUIRuntime/Combine/SwiftUIHarmony/SwiftUI，48s，仅 1 条无害重复 conformance warning）——证明鸿蒙正式构建路径成立，无需 probe 手工链。③ **共享源码缺口精确清单**：同法构建 `--product PhotoCraftMobile` 失败，错误收敛为 6 类 Android-only 符号，全部在 `PhotoCraftDemo.swift`：`AndroidNativeSurface` / `AndroidNativeSurfaceRegistry` / `AndroidNativeSurfaceDelegate`（195/228/1906 行，`AndroidNativeSurfaceDelegate` 定义于 crossswift 的 SwiftUIAndroid）、`AndroidHost.retain(root:)`（2499 行，仅 Android host 有，SwiftUIHarmony 缺 HarmonyHost）、`pc_ime_log` / `pc_ui_bridge_request`（定义被 `#if os(Android)` 包在 146-151 行，但调用点 587/825/893/1085/1490/1513/1621/1622/2736 行没有平台守卫）。关键对称事实：CrossSwift 已有 `HarmonyNativeSurface`（签名与 AndroidNativeSurface 完全一致），只缺 Harmony 版 host + surface registry。下一步（阶段②③）：在 crossswift 的 SwiftUIHarmony 补 `HarmonyHost.retain(root:)` 与 surface registry/delegate（对齐 AndroidHost），在共享源码把 6 类符号做成平台无关抽象或补 `#if` 守卫，再重编 `--product PhotoCraftMobile` 直到通过。未改产品代码、未提交。
- 2026-12-09（第二十刀·规划）：用户决定三端统一 UI 层，鸿蒙产品端改用 CrossSwift，缺什么改 CrossSwift，probe/spike 不进产品。核查限制文档：crossswift 无"勿改"指示、ADR-001 本就支持该方向，真正阻力是三处"未验证/no surface callback"历史结论——已更新 conclusion.md/README.md/pitfalls.md(P-004 closed)，新增 ADR-013（accepted，取代 ADR-001 的鸿蒙产品部分，iOS 用 Apple SwiftUI 不变）。梳理产品端接入缺口四项（Swift 编译链 / Harmony host 挂载 Swift 树 / nativeSurface→XComponent 画布 / 平台服务 C ABI）写入 6.3。编译兼容性验证：`import SwiftUI` 兼容层在 CROSS_SWIFTUI_HARMONY 下自动 re-export SwiftUIHarmony，共享源码无需改 import；手工逐模块 swiftc 会因 package 级成员失败，确认产品端必须用 SwiftPM/CrossXcodeBuild 正式构建。未改产品代码、未提交。下一步：打通"产品端编译共享源码+挂载最小视图"地基。
- 2026-12-09（第十九刀）：继续逐面板迁移，第二个迁的是 **31 种智能滤镜库**，并完成一轮 UI 验证。改动全在 crossswift probe：① SwiftUI `FilterPanelView` 按宿主推送的 `status|/selected|/filter|id|title` 数据渲染标题、状态行、两列可滚动按钮网格，选中项加 `✓`，点按钮走 C ABI `arkts_platform_apply_filter(id)`；② 新增 C ABI `arkts_platform_load_filters()` 与 Swift 导出 `swift_update_filters(text)`，NAPI 补 `setFilterHandlers` / `swiftUpdateFilters`；③ ArkTS adapter 按 `FilterCatalog.ets` 同构表保存 31 个 `{command, params}`，首次 `filter.convertForSmartFilters {}` 后按命令应用，同滤镜用 `layer.smartFilter.setParams`（参数包在 `params` 且带 coalesce），换滤镜/参数化重入先 `layer.smartFilter.delete` 再 add；用 `layerSmart` 状态避免对已是智能对象的层二次 convert；④ UI 验证中发现并修掉三处可见问题：导入提示遮挡标题（缩小文案为 `Imported` 并靠右上）、画布+滤镜面板过高导致历史行被裁切（画布 260→220vp、滤镜滚动区 220→150vp）、刷新按钮随历史增长被挤出屏幕（移到历史行之前）。鸿蒙 6.1 模拟器实测：导入 `pc-test.jpg` 后 31 项目录推送成功；点高斯模糊状态变 `高斯模糊 · 可再编辑`、按钮 `✓ 高斯模糊`、历史出现 `Convert to Smart Object` + `Gaussian Blur`，画布像素与导入前不同（ImageMagick 对比照片条带 mean diff 0.0063，标题区 0）；再点平均切到 `平均 · 可再编辑`、历史只多 `Delete Smart Filter` 未二次 convert，画布变为平均色；UI 结构确认顶部提示、画布、滤镜、历史（含刷新按钮）均可见无重叠。截图 `/tmp/filter-before.jpeg`、`/tmp/filter-after.jpeg`、`/tmp/crossswift-filter-ui-final.jpeg`。未提交。
- 2026-12-09（第十八刀）：在文件桥接之上开始逐面板迁移，第一个迁的是**历史面板**。用户指示"先做文件桥接，再继续面板迁移"。改动全在 crossswift probe：① SwiftUI `HistoryPanelView`（标题/真实历史行/当前步 ✓/刷新按钮/点击行跳转）由 `SwiftUIRuntime` 原语渲染；② 新增 C ABI `arkts_platform_refresh_history()` / `arkts_platform_jump_history(index)` 与 Swift 导出 `swift_update_history(text)`，形成 SwiftUI ↔ ArkTS 适配闭环；③ NAPI 补 `engineHistory` / `engineExecute` / `enginePresent` / `setHistoryHandlers` / `swiftUpdateHistory`；④ ArkTS `Gallery.ets` 解析 `pc_engine_history` 的 `labels/current`，把真实历史推回 SwiftUI，点击行发 `history.selectState {"state":i}` 并 present。实测：导入 `pc-test.jpg` 后 SwiftUI 面板显示 `✓ 1 Open`，点击历史行执行跳转后仍稳定显示该行、无崩溃；画布继续显示引擎导入的真实照片。截图 `/tmp/crossswift-panel-migration.jpeg`。面板不再是静态壳，真实数据与命令都已接通。未提交。
- 2026-12-09（第十七刀）：先做文件桥接，为逐面板迁移打通“打开照片→可编辑文档”。用户指示“先做文件桥接，再继续面板迁移”。链路：SwiftUI `Open file` / `Open photo` 按钮 → 新增 C ABI `arkts_platform_open_file()` / `arkts_platform_open_photo()` → `canvas_slice.cpp` 保存并调用 ArkTS handler → `picker.DocumentViewPicker` 或 `photoAccessHelper.PhotoViewPicker().select()` → `fileIo.open(uri, READ_ONLY)` → NAPI `engineImportFd(fd)` → `pc_engine_import_fd` + `pc_engine_present`，fd 由调用方关闭、引擎内部 dup。新增 NAPI `setOpenFileHandler` / `setOpenPhotoHandler` / `engineImportFd`，`engineImport(path)` 保留但不再用于正常图片导入（沙箱路径不可读）。SwiftUI 侧不依赖平台 API，只用 C ABI 请求宿主能力，后续迁入的面板可直接复用。文档第 6 节与 6.1 节同步更新。改动在 crossswift probe（`GalleryHostStub.swift` / `canvas_slice.cpp` / `Gallery.ets` / `index.d.ts`），不改 PhotoCraft 产品代码。验证：鸿蒙 6.1 模拟器选择真实照片后画布显示该图片（截图 `/tmp/crossswift-file-bridge.jpeg`），引擎无 active-document 错误。未提交。
- 2026-12-09（第十六刀）：把真实引擎（PhotoCraft C ABI）接进 CrossSwift 画布切片，验证 **SwiftUI 驱动的画布由真实引擎渲染像素**，并实测性能回答"渲染层用 CrossSwift 是否有损失"。用户同意长期完善 CrossSwift、鸿蒙迁共享 SwiftUI，并特别要求关注图片渲染性能。结论：**渲染层没有走 CrossSwift**——CrossSwift 只负责 UI 控件树与 XComponent 定位，像素始终是 native wgpu 经 `OHNativeWindow` 直出，所以不存在"图片渲染走 CrossSwift 的性能损失"。实现（`CROSS_PROBE_ENGINE=1` 开关，默认关、保持 probe 轻量）：① CMake 加 PhotoCraft FFI 的 include/link dir + `photocraft_mobile_ffi` 链接、`-DCROSS_PROBE_ENGINE=1`；② 52MB FFI.so 拷进 probe `entry/libs/arm64-v8a/` 打进 HAP；③ `canvas_slice.cpp` 的 XComponent 回调里 `pc_engine_attach/create`，`canvasPaint` 改走 `pc_engine_clear`（wgpu clear+present）；④ 校验 `pc_engine_abi_version()==2`；⑤ d.ts 补 engineImport/engineDiag/enginePerf。实测 rev 0→1→2 画布红→绿→蓝，全是引擎 wgpu 像素。**踩坑（关键）**：`pc_engine_clear` 内部已 `queue.present(frame)`，额外调 `pc_engine_present()` 因无 active document 返回错误、把画布覆盖回默认蓝色——去掉后正常。性能实测（`std::chrono` 包 `pc_engine_clear`，模拟器软件 GPU）：单次 clear+present **1.4–3.6 ms**（6 次采样：2983/1819/2939/3566/3583/1440 µs，均值≈2.7ms）；计时区间只含 native wgpu 调用，CrossSwift 完全不参与，证明渲染热路径与 UI 框架无关。图片 `pc_engine_import_path('/data/local/tmp/pc-demo.jpg')` 返回 -2（鸿蒙 app 沙箱无法读 /data/local/tmp），属文件访问问题、非画布链；后续可用 ArkTS fileIo 开 fd 走 `pc_engine_import_fd` 解决。改动全在 crossswift probe（新增 canvas_slice.cpp + CMake/probe.cpp/d.ts/Gallery.ets + FFI.so），不改 PhotoCraft 运行代码、不影响现有 bundle。截图 `/tmp/crossswift-eng-final{0,1,2}.jpeg`。未提交。
- 2026-12-09（第十五刀）：把第十四刀的画布从 ArkUI 背景色模拟升级为**真实 XComponent + native 像素绘制**，在 6.1 模拟器跑通。用户决定长期完善 CrossSwift、让鸿蒙 UI 迁到共享 SwiftUI；先查证历史：ADR-001 定"iOS 原生、Android/Harmony 用 CrossSwift"，P-004 记当年 CrossSwift 鸿蒙宿主拿不到 XComponent GPU surface，故画布走原生 `editor_surface.cpp`、UI 顺手写 ArkUI——与用户记忆一致（高保真要求 + 当时不允许改 CrossSwift）。CrossSwift 归属查证：GitHub 公开仓库 `github.com/crossswift/crossswift`、MIT 许可（Copyright 2025 LiJianying），修复可回流上游、所有人可用，不是个人独享。本次改动全在 crossswift 的 `HarmonyRuntimeProbe`：① 新增 `canvas_slice.cpp`——XComponent 回调拿 `OHNativeWindow`，`canvasPaint(revision)` 走 `RequestBuffer → OH_NativeBuffer_FromNativeWindowBuffer → MapAndGetConfig → 填 RGBA 斜纹 → FlushBuffer`；② `probe.cpp` 的 Init 调 `RegisterCanvasSliceApi` 注册 `canvasPaint`/`canvasReady` 并绑 XComponent 回调；③ CMakeLists 把 `canvas_slice.cpp` 加入 so、链接 `native_buffer`/`native_window`；④ d.ts 补两个导出；⑤ `Gallery.ets` 新增 `CanvasSlice` 组件（XComponent `libraryname:'swiftprobe'` + `@Watch('revision')` 重绘），替换原背景色分支。**实测**：hilog 出现 `XComponent[swift-native-surface-1] native OnSurfaceCreated`；首帧蓝底斜纹（真 buffer 像素），点按钮 revision 0→1、画布蓝→绿斜纹，NativeWindow buffer 递交成功。修一处字节序（OHOS surface 内存为 RGBA，低字节=R）。仍未验证引擎本体接入（52MB FFI，属 PhotoCraft 适配层，引擎路径已由 S3 单独证明）。截图 `/tmp/crossswift-realpix-final.jpeg`。不改 PhotoCraft 运行代码、不影响 dev.photocraft.harmony；改动未提交。
- 2026-12-09（第十四刀）：鸿蒙 UI 迁移 CrossSwift 的最小垂直切片，**在 6.1 模拟器跑通，通过**。用户问"双实现分叉是不是 CrossSwift 实现不了才各自原生"，结论：不是能力死路，是历史选择固化成的技术债（当年 `conclusion.md:99` "Harmony UI host unproven"、pitfalls P-004 缺 XComponent GPU surface，画布只能原生、UI 顺手原生；`SwiftUIHarmony` 后端一直存在）。用户选"先做最小验证切片"档。切片改 crossswift 的 `HarmonyRuntimeProbe`（`CROSS_PROBE_ONLY=1` 模式，DazzUI 私有包不存在，默认 gallery 路径编不了）：① `GalleryHostStub.swift` 空壳改为挂载一份最小 SwiftUI 视图（Text + Button + `Color.clear.frame()._semanticNativeSurface(token:1, revision:状态)`，只用 SwiftUIRuntime 原语）；② probe 自带的老 `HarmonyBackend.swift` 的 `nativeSemanticKinds` 补 `"nativeSurface"`（Sources 正式版的未提交草稿已有，probe 这份漏了——这就是起初画布节点渲染不出来的根因）；③ probe 的 `Gallery.ets` 加 `nativeSurface` 渲染分支（用 ArkUI Stack + 背景色按 revision 换色，代替真实引擎画布）；④ 同一 stub 的事件处理补 `case 11`（ArkUI 的 tap 用 event 11，原 stub 只处理 case 1，导致按钮点了无反应）。**实测**：树节点类型 `group,text,text,button,nativeSurface`；画布节点 `id=swift-native-surface-1`、`[56,595][1264,1505]`（260vp×2.625）；点"Repaint canvas"三次，`Paint command #0→#3`、画布颜色 `蓝#1A73E8→绿#34A853→黄#FBBC05→红#EA4335` 循环正确。证明 SwiftUI 树能在鸿蒙宿主上拥有画布节点、且 SwiftUI 交互能驱动画布属性变化。**未验证**：真实 XComponent + native 引擎绘制（画布内容用 ArkUI 背景色代替）。不改 PhotoCraft 任何文件、不影响 dev.photocraft.harmony bundle；改动仅在 crossswift probe 的三个文件。截图 `/tmp/crossswift-slice-final.jpeg`。
- 2026-12-09（第十三刀）：鸿蒙调色补齐 4.1/4.2/4.5 的 28 种调整，并修掉第十二刀引入的「假可点」回归。第十二刀把调色的光效/色彩/细节/光线矫正四项全放开可点，但参数面 `ColorBody` 仍只有亮度/对比度两个滑杆、切换子项只换高亮不改内容，违背本节「未接的项灰色不可点、不伪造结果」。本次把参数面接成真实命令：光效（`brightnessContrast`/`exposure` 分组调整层）、色彩（`hueSaturation`/`vibrance`/`colorBalance` 分组调整层，色温/色调走 midtones 三元组）、光线矫正的自动色调/对比度/颜色，以及一次性校正五项（`desaturate`/`equalize`/`shadowsHighlights`/`replaceColor`/`matchColor`，作用于像素图层）。细节 11 层从共享 `DetailAdjustPanel.swift` 准确移植到独立 `AdjustCatalog.ets`：反相/阈值/色调分离/黑白/可选颜色/通道混合器/照片滤镜/渐变映射/颜色查找/色阶/曲线，走 `layer.newAdjustmentLayer.<kind>` 建层、`layer.setAdjustment` 改参数、同组共用一个 coalesce 键；通道混合器的灰行是 `[r,g,b,0]` 且 `monochrome:true`，可选颜色带 `colors` 范围。滑块即时提交（鸿蒙模拟器无拖动手势回调，连续变化用同一 coalesce 键合并为一步撤销）。修复两个移植陷阱：空参数 `{}` 与 name/coalesce 合并时不能留悬空逗号；`layer.setAdjustment` 的参数平铺在顶层、不包 `params`（与 `smartFilter.setParams` 不同）。ArkUI `@Builder` 对「builder 内多次读同一 @State 再取对象」会缓存不刷新，改为把选中的 `DetailKind` 对象本身存成 @State 后参数面正常切换。鸿蒙 6.1 模拟器实测：亮度滑杆建 `Brightness/Contrast` 层且改像素、色彩字段条切 hsl 三滑杆、细节反相/阈值/照片滤镜参数面正确切换并建层（历史 `New Invert Layer`/`New Photo Filter Layer`）、照片滤镜暖色预设生效、光线矫正五项瓦片齐全且选中像素图层后「去色」成功；无崩溃。不改 iOS/Android/CrossSwift。

- 2026-12-09（第十二刀）：鸿蒙端 UI 与功能对齐共享宿主。鸿蒙是独立原生 ArkUI 单文件（`mobile/harmony/.../Index.ets`），不走 CrossSwift SwiftUI，此前停在第四刀的九组纯文字工具坞、只有编辑/调色/文字可用。本次把 4.1 的十组一级工具坞、图标+文字 tile、选中态 accent 全部对齐；顶部撤销/重做/图层改图标并补历史入口。功能上把原灰显的滤镜/选区/消除/马赛克接成可用：智能滤镜库 31 种全量（`FilterCatalog.ets` 从共享 `DesktopToolPanel.swift` 准确移植命令与参数，`convertForSmartFilters` → `filter.*` → `layer.smartFilter.setParams` 链不变）、矩形选区（`select.rect` + 羽化 + 清除）、消除·自动（`edit.contentAwareFill` 需选区）、马赛克直达像素化族、历史列表与跳转。NAPI 桥新增 `history()` 导出 `.so` 已有的 `pc_engine_history`（grep 确认符号存在，无需重编 FFI）。C++ 侧 `editor_surface.cpp` 与 `index.d.ts` 同步。图标用 Unicode 字形而非未文档化的 `sys.symbol.*`（SDK 明文只列 5 个符号名，赌未列名字风险高）。鸿蒙 6.1 模拟器（1320×2856 竖屏手机，对标 iPhone）实测：工具坞十组图标+文字+选区齐全、横滚正常；滤镜库高斯模糊改像素且可再编辑、半径滑杆生效；选区建立→消除新建图层；历史记录 Open/Convert to Smart Object/Gaussian Blur/Rectangular Marquee/Content-Aware Fill 且跳转有效；马赛克直达像素化族；无崩溃。贴纸/边框/涂鸦仍灰显（无引擎命令，符合 4.4）。不改 iOS/Android/CrossSwift。
- 2026-12-09（第十一刀）：修复共享 Demo（`PhotoCraftDemo.swift`）一级工具坞“滤镜”入口灰显不可点——`selectGroup(.filter)` 早已接入智能滤镜库，但 `EditorToolBar` 漏传 `extraAvailable: [.filter]`，与 4.1“滤镜已接且须可点”的契约冲突；iOS 宿主此前已正确传参，本次让共享 Demo（Android/Harmony 走这条）对齐。同时确认 CrossSwift 已补齐 PhotoCraft 两端 80 个 SF Symbols（工具坞图标不再退化为圆圈，见工作记忆）。诊断中确认工具坞 10 组全渲染、横滚正常、tile 宽度两端一致（46 vs 48pt），无布局 bug；灰显组对比度 Android 偏低记为观察项，不改全局 disabled 视觉。
- 2026-12-09（第十刀）：桌面功能第四批，一次性校正补齐——校正 tab 从去色/均衡扩到阴影高光/替换颜色/匹配颜色三项（`image.adjustments.shadowsHighlights/replaceColor/matchColor`），用引擎测试已验证的典型参数一键应用，复用 4.3 的 `applyCorrection` 与瓦片原语，零新交互。`hdrToning` 因会扁平化整个图像且仅 16-bit/RGB 可用，不接为移动端一键项。Rust 新增 `mobile_one_shot_corrections_are_accepted`。iOS 验收见工作记忆；Android CrossSwift 编译 + 设备实测见工作记忆。见 4.5 节。
- 2026-12-09（第九刀）：桌面功能第三批，智能滤镜库从 5 种扩到引擎全部 31 种 `filter.*`（模糊 8 / 锐化 5 / 杂色 4 / 像素化 1 / 风格化 3 / 扭曲 6 / 其它 4），按族分节平铺；`SmartFilterParam` 增枚举选项瓦片与布尔开关原语（mode/size/type/method/preserve/distribution/quality 等）。原灰显“马赛克”一级组接入，直达滤镜库像素化族。Rust 新增 `mobile_all_builtin_filters_work_as_smart_filters`，验证 31 种全部可 add + setParams（曾据此抓出 setParams 参数须包在 `params` 字段、offset 用 horizontal/vertical/undefinedAreas）。实现中又抓出并修掉两个潜伏 bug：Swift 端 `wrapSetParams` 未把参数包进 `params`（枚举参数会被引擎拒绝）、滑杆 binding 的 `set` 未提交命令（拖动不生效）。iOS 验收：iPad 全套 51/51 通过，iPhone SE 三个新测试通过（小屏需横滑工具坞才能点马赛克）。Android：CrossSwift 编译通过 + 设备实测（详见工作记忆）。见 4.4 节。
- 2026-12-09（第八刀）：桌面功能第二批，四类一次接入共享 SwiftUI——① 智能滤镜库（高斯模糊/USM 锐化/马赛克/扭曲/findEdges）：`filter.convertForSmartFilters` 转智能对象后 `layer.smartFilter.setParams` 改参数，避免 destructive 滤镜逐次叠加；② 调色一次性校正（去色/均衡，`image.adjustments.desaturate/equalize`）；③ 消除·自动（`edit.contentAwareFill`，需选区，输出到新层）；④ 编辑·透视（`image.perspectiveCrop` 四角矫正）。新增数据驱动的 `DesktopToolPanel`，与现有工具一样一次一个、✕ 关闭。入口挂在原灰显的“消除”组（现已可用），foot 二级给 滤镜库/校正/自动/透视 四个 tab。Rust 侧新增 `mobile_desktop_tools_commands_are_accepted`（验证四类命令链，曾据此抓出 `select.rect` 用 x/y/width/height 而非 rect）、`mobile_smart_filter_panel_keeps_one_editable_filter`（验证 add→setParams→delete+add 全程只有一个智能滤镜，不叠加）。iOS 验收：iPad 全套 49/49 通过，iPhone SE 四个新测试 4/4 通过。滤镜栈管理、消除基础/修补、涂鸦/贴纸/边框、矫正仍灰显未接，见 4.3 节。只做 iOS 共享 UI，Android/Harmony/CrossSwift 不动。
- 2026-12-09（第七刀）：调色·细节接入 11 种桌面调整层（反相/阈值/色调分离/黑白/可选颜色/通道混合器/照片滤镜/渐变映射/颜色查找/色阶/曲线）。均为可再编辑、可撤销的真实调整图层，复用共享的建层/拖动合并/重置/选区蒙版逻辑；按参数形态分一键/单值/多通道/预设/曲线五组，沿用现有共享组件。色阶与曲线本批以预设曲线瓦片接入，完整控制点编辑面列为待定决策。新增 UI 用例覆盖建层、单步撤销与选区蒙版；iOS 模拟器验收：iPad 45 项中 44 项一次通过、1 项文字输入偶发重复（单独复跑通过，与本改动无关），iPhone SE 关键流程 3/3 通过。Rust 侧新增 `mobile_detail_adjustment_presets_are_accepted`，逐一验证 19 组预设的 create 与 setAdjustment 参数都被引擎接受（曾据此抓出通道混合器灰行必须是 4 元素 `[r,g,b,constant]`）。Android/Harmony/CrossSwift 不动。见 4.2 节。
- 2026-12-08：v0 草案创建，确定三层坞、画布不动、一次一个工具、裁切独立参数面与矩形交互；Phase 1 限定 iOS。
- 2026-12-08：Phase 2 产品毕业完成（目录、包名、应用名、bundle id、测试环境变量），删除/移出演示 surface 依赖。
- 2026-12-08：Phase 1 两刀——先加 `EditorDock` 工具条与调整分类胶囊；随后对齐 Compositor/参考视频：进入工具后底栏保留为一条——✕ 在左、二级分类在中间、✓ 在右，参数面平铺在其上方；去掉面板标题、“收起”文字、卡片底色与提示文案。
- 2026-12-08：第三刀——参数面改为覆盖画布，画布 bounds 与原生画面尺寸不再随面板变化；底栏固定 56pt；变换的“应用/重置”收进脚位（✓ 应用草稿、✕ 放弃会话），滑块各带单条还原；新增画布 frame 不变的 UI 用例。
- 2026-12-08：收口——图层面板隐藏头部后，非列表页（属性/结构操作）在面板顶部保留 Back，不再无路可退；姿态骨架把关键点数量暴露为可访问性读数，测试不再依赖调试状态行。
- 2026-12-09（第六刀）：选区有了绘制路径——脚位新增 智能/矩形/套索 三个方法：矩形在画面拖出 `select.rect`，套索拖出多边形 `select.lasso`（均在文档像素、可带羽化），面板给羽化滑杆与 反选/全选/羽化当前/清除选区；选区以黑色衬底+白色虚线的轮廓常驻画布，精确形状未知（AI 蒙版、反选、撤销）时退回 `selectionBounds`；已有具体选区后隐藏 AI 检测框。共享面板由 `AIControlPanel` 更名为 `SelectionPanel`（Android 宿主同步改名，仍只开智能方法）。新增 UI 用例 `testRectSelectionDrawsScopeAndOutline`、`testLassoSelectionCommitsPolygon`；iOS iPad 42/42、iPhone SE 选区与工具条 4/4 通过。未接：画笔/橡皮选区、磁性套索、色彩范围、天空、液化。
- 2026-12-09（第五刀）：按“选区是作用域、蒙版是图层属性”重排——一级工具条新增“选区”（编辑与调色之间），AI 识别/设为选区/生成蒙版归入该工具；调色移除“局部”，光效恢复 亮度/对比度/曝光/补光；选区消费后不再自动清空（引擎新增 `keepSelection`，桌面默认仍为清空），画布顶部常驻“选区已启用 · 清除”chip，调色面板显示“作用于选区”，直到手动清除。iOS iPad 40/40、SE 7/7 通过；Android 共用代码已交叉编译（未部署）；鸿蒙未改。
- 2026-12-09（第四刀）：底部条与参数条统一为共享组件——`EditorBar`/`EditorBarIcon`/`PanelTile`/`PanelTab`/`PanelSliderRow`/`.editorPanel()`，一级工具条、脚位、调色参数条、旋转快捷项、裁剪比例条、文字字号共用同一套几何与选中样式；“局部”不再弹系统抽屉，选区检测在同一张调色面板内展开且滑杆保持挂载；文字脚位去掉“输入文字后点 ✓ 添加图层”提示（✓ 置灰即未就绪）；接入桌面端光线矫正（自动色调/自动对比度/自动颜色，各一步可撤销）。iOS iPad 40/40 通过（SE 关键流程另行复跑）。
- 2026-12-09（第三刀）：旋转面板去掉固定高度与内部撑满的 ScrollView，改为内容高度（不再留空）；调色改为参考同类产品的“单滑杆 + 图标条”，局部作为光效条内第一项；桌面端的裁剪比例预设接入移动端（原始/自由/1:1/3:4/4:3/9:16/16:9，选后锁定比例，裁剪范围以图像显示区为界）；旋转的四个快捷操作改成图标+文字瓦片。iOS iPad 39/39、SE 关键流程通过。
- 2026-12-09（第二刀）：iOS 先行的交互修正与扩容——参数面改为内容高度（光效 4 行、色彩 6 行，不再固定 180pt）、去掉参数面与脚位之间的分割线、文字改为内嵌参数面（多行输入/字号/颜色/对齐，✓ 创建图层）、按住看原图改为单色眼睛图标按钮、图层列表用眼睛图标表达可见性、行底色+左侧橙条表达选中（去掉行尾勾）。滤镜组接入 9 个预设（Color Lookup 调整图层，可再编辑、可撤销）；光效补入“补光”，色彩补入色相/明度/鲜艳度/色调。“局部”明确为“局部选区”并带一行说明。iOS iPad 38/38、SE 关键流程通过；Android 共用代码已通过交叉编译，鸿蒙待同步。
- 2026-12-09：第四刀——九组一级菜单落地三端：滤镜/编辑/调色/消除/文字/贴纸/边框/涂鸦/马赛克；编辑与调色的二级条目与 ✕/✓ 同排；未接组与条目不伪造、灰显不可点。图层移到顶栏，移动收进图层面板，“局部”打开选区流程。iOS/Android 共用同一套组枚举与头部组件；鸿蒙 ArkUI 同步实现。iOS iPad 36/36、SE 关键流程通过；Android 模拟器与鸿蒙模拟器已部署并截图对比。
