# 加班统计工具

记录上下班时间，按月统计加班时长。无需注册，打卡记录不会上传到项目服务器。

## 选一种打卡方式

| 方式 | 要求 | 指南 |
| --- | --- | --- |
| iOS App | iOS 27+ | [安装](ios/README.md) |
| Android App | 安卓 8.0+ | [安装](android/README.md) |
| 快捷指令+网页 | iPhone | [教程](docs/WEB.md) |

### 使用 iOS 或 Android App

- **iOS**　[下载 IPA](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.18)。首次使用 AltStore Classic 安装需要一台 Mac 或 Windows 电脑。
- **Android**　[下载 APK](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.4.2)。可在手机上直接安装，不确定选哪个安装包时下载通用版 `universal`。

安装后，在「设置 → 计算」确认工作日下班时间。上下班时各在「今天」点一次「记录打卡」，当天的记录就会自动计入月报。

- **漏打或打错了**　在「记录」里点开日期，补录或删除单笔打卡。当天还没有记录时，在「今天」点「补录」并选择日期。
- **查看和分享**　在「统计」里切换月份，查看加班时长、热力图和每周趋势。点右上角可分享月报图片或导出当月 CSV。

### 使用 iOS 快捷指令和网页

先开启 iCloud 云盘，再在 iPhone 上[添加打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc)，上下班各运行一次。首次运行后会生成 `iCloud 云盘 → Shortcuts → overtime_log.json`，以后的打卡都写入这份文件。

看月报时，用手机或电脑[打开网页](https://calculate-overtime.vercel.app/)，点「导入 JSON」选择这个文件。**网页不会自动读取新打卡**，下次查看时需要重新导入最新文件。详见[首次打卡、电脑查看和网页补录](docs/WEB.md)。

## 网页版预览

手机浏览器中的浅色与深色月报。两张图使用同一份[虚构打卡数据](docs/preview/overtime_log.example.json)，共 23 天、64 次打卡。

<p align="center">
  <img src="docs/preview/web-light.png" width="46%" alt="浅色主题下的手机网页版，展示 2026 年 10 月加班统计和打卡热力图">
  <img src="docs/preview/web-dark.png" width="46%" alt="深色主题下的手机网页版，展示同月加班统计和打卡热力图">
</p>

## 加班怎么算

默认下班时间为 **17:30**，可在设置中修改。中国大陆节假日和调休安排优先于星期判断。

| 日期 | 计算方式 | 示例 |
| --- | --- | --- |
| 工作日，含调休上班日 | 从下班时间算到最后一次打卡，提前离开记 0 | 19:00 最后打卡，计 1 小时 30 分 |
| 休息日，含法定假日 | 算第一次到最后一次打卡的间隔，只有一次记 0 | 09:00 和 15:00 打卡，计 6 小时 |

不扣午休，不合并跨午夜记录。手机 App 按北京时间分日，网页按浏览器本地时区分日。详见[计算规则与节假日](docs/DATA_FORMAT.md#计算规则)。

## 备份与换机

各端不会自动同步。换机、卸载或更换打卡方式前，先保存一份包含所有月份的 **JSON 备份**，并确认最近的打卡也在里面。CSV 仅供查看当月报表。

- **手机 App**　在「设置 → 备份与恢复」点「导出完整 JSON」，把文件保存到 App 之外。换机后在同一位置选择「导入 JSON 备份」。
- **网页**　平时备份 `overtime_log.json` 即可。在网页上改过记录，请先点「导出备份」，再按[补录与保存步骤](docs/WEB.md#保存网页补录)更新原文件。

[JSON 格式与导入规则](docs/DATA_FORMAT.md) · [开发、测试与打包](docs/DEVELOPMENT.md) · [反馈问题](https://github.com/NiceXHZ/calculate_overtime/issues)

项目采用 [GPL-3.0](LICENSE)。第三方来源与许可见 [Android](android/THIRD_PARTY_NOTICES.md)、[网页](web/THIRD_PARTY_NOTICES.md)和 [iOS 日历资源](ios/App/Holidays)。
