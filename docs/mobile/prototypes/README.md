# Mobile prototypes

原型只用于先固定布局、信息架构和交互，不替代 SwiftUI / CrossSwift 实现。原型中的动作名称应对应真实的 PhotoCraft 命令、事件或任务；未接通的能力必须明确标注。

## 当前产品原型

| 路径 | 状态 | 覆盖内容 |
|---|---|---|
| [`product-v3/`](product-v3/) | **CURRENT** | 手机九屏、Pad 四屏、桌面四屏；图库、项目、编辑、调整、选区、相机、联机、批量、历史、按住对比、人物蒙版，以及桌面功能到移动端的落点清单 |

从仓库根目录打开：

```sh
open docs/mobile/prototypes/product-v3/index.html
```

常用深链：

```text
docs/mobile/prototypes/product-v3/index.html?phone=camera-tether#phone
docs/mobile/prototypes/product-v3/index.html?phone=batch
docs/mobile/prototypes/product-v3/index.html?phone=history
docs/mobile/prototypes/product-v3/index.html?pad=camera
docs/mobile/prototypes/product-v3/index.html?desktop=tether
```

PhotoCraft v3 的设计判断：主区优先显示照片，实时取景只是可收起的面板；批量处理从本次拍摄列表或图库多选进入，普通参数直接批量应用，AI / 模型操作只是可选的按图处理，配方用于保存一组可复用操作；历史是可跳转列表；手机、Pad、桌面共享同一套功能规则，只改变密度和摆放。

## 已清理的旧原型

旧的 `camera-dial.html` 已从活动原型目录移除。相机页的实现证据和仍待完成的传输边界保留在 [`../spikes/S17-camera-page.md`](../spikes/S17-camera-page.md)、[`../spikes/S21-camera-focus-white-balance.md`](../spikes/S21-camera-focus-white-balance.md)、[`../spikes/S23-camera-ffi-tether.md`](../spikes/S23-camera-ffi-tether.md) 和 [`../spikes/S26-live-view.md`](../spikes/S26-live-view.md)；不要把历史 HTML 当作当前产品契约。

实现变更应同时更新：

- `product-v3/` 中受影响的交互说明；
- 对应的 `mobile/spike/` 实现与测试证据；
- [`../plan.md`](../plan.md) 中的任务状态和性能 / 真机验收记录。
