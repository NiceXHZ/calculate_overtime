# 加班统计工具

用手机 App 打卡、看月报，或用 iPhone 快捷指令打卡、在网页上统计。无需注册。

| 使用方式 | 入口 | 使用说明 |
| --- | --- | --- |
| 网页 | [打开网页](https://calculate-overtime.vercel.app/) · [添加打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc) | [导入记录、补录与保存](docs/WEB.md) |
| iOS 27 及以上 | [下载 IPA](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.18) | [安装、小组件与 App 内置动作](ios/README.md) |
| Android 8.0 及以上 | [下载 APK](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.4.2) | [安装、升级与快捷打卡](android/README.md) |

## 开始使用

- **快捷指令 + 网页**　上下班时各运行一次快捷指令。查看月报时，在网页点「导入 JSON」，选择 `iCloud Drive/Shortcuts/overtime_log.json`。有新打卡后需重新导入。
- **只用网页**　点「体验示例」试用，或点「新建记录」手动补录。已有 JSON 文件可直接拖入网页。
- **手机 App**　在「今天」点「记录打卡」，漏打时点「补录」。在「记录」查看明细，在「统计」查看或分享月报。

## 加班怎么算

默认下班时间为 **17:30**，可在设置中修改。中国大陆节假日和调休安排优先于星期判断。

| 日期 | 计算方式 | 示例 |
| --- | --- | --- |
| 工作日，含调休上班日 | 从下班时间算到最后一次打卡，提前离开记 0 | 19:00 最后打卡，计 1 小时 30 分 |
| 休息日，含法定假日 | 算第一次到最后一次打卡的间隔，只有一次记 0 | 09:00 和 15:00 打卡，计 6 小时 |

不扣午休，不合并跨午夜记录。手机 App 按北京时间分日，网页按浏览器本地时区分日。详见[计算规则与节假日](docs/DATA_FORMAT.md#计算规则)。

## 备份与换机

**记录保存在本机，三端不会自动同步。** 更新节假日只下载公开日历，不上传打卡记录。

1. 在手机 App 的「设置 → 备份与恢复」导出完整 JSON，网页点「导出备份」。
2. 将文件保存到应用之外，确认可以打开。卸载、换机、换签或清理浏览器数据前务必完成这一步。
3. 在另一端导入 JSON。手机 App 可选择合并或替换，网页会替换当前工作区。CSV 仅供查看月报，不能恢复记录。

[JSON 格式与导入规则](docs/DATA_FORMAT.md) · [开发、测试与打包](docs/DEVELOPMENT.md) · [反馈问题](https://github.com/NiceXHZ/calculate_overtime/issues)

项目采用 [GPL-3.0](LICENSE)。第三方来源与许可见 [Android](android/THIRD_PARTY_NOTICES.md)、[网页](web/THIRD_PARTY_NOTICES.md)和 [iOS 日历资源](ios/App/Holidays)。
