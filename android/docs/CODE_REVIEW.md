# Android 版本复查

[0.4.2 发布包](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.4.2) · [构建与签名](../../docs/DEVELOPMENT.md#android) · [设备验收](DEVICE_CHECKLIST.md)

## 0.4.2 发布结果

| 检查项 | 结果 |
| --- | --- |
| 本地测试 | 112 项通过，覆盖存储、节假日、补录失败重试、历史搜索、月报、作者链接、许可详情返回、图标及小组件 |
| Android Lint | 0 个错误、27 个警告、1 条提示 |
| 安装包 | 四种 ABI 与通用包均为 versionCode 14，签名与 0.4.1 一致，ZIP 和 ELF 对齐检查通过 |
| 发布附件 | 5 个 APK、`SHA256SUMS.txt` 和 `PACKAGE_REPORT.json` 的远端哈希均与本地一致 |

界面截图来自 Robolectric，关闭了 GPU 玻璃采样。实际折射、桌面裁切、后台触感和锁屏行为仍需真机检查。

## 后续版本复查

1. 核对 [Gradle 配置](../app/build.gradle.kts)、首页下载链接、Android 使用说明和发布标签。
2. 在测试数据上验证升级、导入合并、替换、损坏原件保留和恢复。确认保存失败时补录内容仍在。
3. 对照三端日历，核对月报、分享图片和 CSV 的月份与加班时长。
4. 比较新旧 `PACKAGE_REPORT.json` 的包名和证书指纹，确认版本号递增。上传后核对各附件 SHA-256。

[0.3.6 及更早版本的完整复查记录](https://github.com/NiceXHZ/calculate_overtime/blob/v0.4.0/android/docs/CODE_REVIEW.md)
