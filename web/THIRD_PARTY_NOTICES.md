# 网页来源与许可

网页结构、交互、计算与玻璃渲染代码由本项目维护，采用 GNU GPL-3.0；许可全文随静态产物保存在 [licenses/GPL-3.0.txt](licenses/GPL-3.0.txt)。项目源码及说明见 [calculate_overtime](https://github.com/NiceXHZ/calculate_overtime)。

## 设计与技术参考

参考 [cocolayuan/liquid-glass](https://github.com/cocolayuan/liquid-glass) 介绍的边缘折射、镜面高光及场景对齐思路。网页的轻量渲染器为独立实现，未引入该仓库源码或 React 组件依赖；只在顶部导航和底部操作栏生成有界位移贴图，普通统计面板使用半透明材质。

## chinese-days

`chinese-days.js` 封装了 [chinese-days 2.0.0](https://registry.npmmirror.com/chinese-days/2.0.0/files/dist/chinese-days.json) 的 2004–2027 年日历，采用 MIT License，全文见 [licenses/chinese-days-MIT.txt](licenses/chinese-days-MIT.txt)。联网通过 npmmirror 和 jsDelivr 获取更新。

## holiday-cn

Copyright (c) 2019 NateScarlet. 内置 2025、2026 年节假日安排来自 [NateScarlet/holiday-cn](https://github.com/NateScarlet/holiday-cn)，采用 MIT License，全文见 [licenses/holiday-cn-MIT.txt](licenses/holiday-cn-MIT.txt)。

`holidays.js` 将仓库现有 Android 内置 JSON 无内容改动地打包为 JavaScript，保留上游 `papers` 中的官方通知来源。仅在完整日历不可用时作为备用。
