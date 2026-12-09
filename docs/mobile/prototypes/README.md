# Mobile prototypes

原型用于评审布局、信息架构和交互，不替代原生实现；未接通的能力必须明确标注。

## 当前评审入口

| 路径 | 版本与状态 | 覆盖内容 |
|---|---|---|
| [打开产品原型](product/index.html) · [说明](product/README.md) | **v4.4 · 待评审 · 2026-12-07** | 手机、Pad、桌面；图库、项目、编辑工具、历史、相机发现、连接与直接监看、联机监视器、回放与批量流程、异常恢复、动效与窗口切换 |

从 PhotoCraft 仓库根目录打开：

```sh
open docs/mobile/prototypes/product/index.html
```

常用深链：

- [手机总览](product/index.html#phone)
- [发现相机](product/index.html?phone=camera-connect#phone)
- [手机历史浮层](product/index.html?phone=history#phone)
- [联机监视器](product/index.html?phone=camera-tether#phone)
- [大屏监视器](product/index.html?phone=camera-tether&monitor=large#phone)
- [关闭监视器](product/index.html?phone=camera-tether&monitor=off#phone)
- [滤镜](product/index.html?phone=filter#phone)
- [单张回放](product/index.html?phone=capture-review#phone)
- [批量入口](product/index.html?phone=batch#phone)
- [Pad 相机发现](product/index.html?pad=camera-connect#pad)
- [桌面相机发现](product/index.html?desktop=camera-connect#desktop)
- [Pad 相机监看](product/index.html?pad=camera#pad)
- [桌面联机](product/index.html?desktop=tether#desktop)

v4.1 的视觉方向是暖白管理页、深色编辑与拍摄页、单橙强调、小圆角和贴边面板。
手机保留「图库 / 相机 / 项目」三个入口；编辑与监看隐藏根导航，Pad 与桌面提高密度。
v4.3 将连续调整合并提交，历史改为浮层，连接后直接监看，固定常用曝光与快门。
完整页面关系见 [产品说明](product/README.md)；本次的返回、草稿、状态来源与动效约定见 [交互与落地规则](product/interaction-spec.md)。

## 旧版本与实现证据

原 `product-v3/` 已被 v4.1 替代并移除；Compositor 中的 v4.1 源目录也已迁出，后续统一维护本目录。
更早的相机单页 `camera-dial.html` 已移除。旧版本的原生实现进度保留在
[移动端实现记录](product/implementation-notes.md)，对应验证材料见 [spike 索引](../spikes/README.md)。

本次迁移不改变 Android、iOS 或鸿蒙的实现状态。评审通过后，再按确定的页面和交互安排对齐工作，
并在 [移动端计划](../plan.md) 中记录验收结果。

v4.4 为三种尺寸补齐相机根入口、Wi-Fi / USB 发现、手动地址与连接恢复，监看中可返回查找其他设备。
