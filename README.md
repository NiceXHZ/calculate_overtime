# 加班统计工具

记录上下班时间，按月统计加班时长。无需注册，打卡记录不会上传到项目服务器。

## 选一种打卡方式

| 使用方式 | 在哪里打卡 | 在哪里看月报 |
| --- | --- | --- |
| iOS 快捷指令 + 网页 | 在 iPhone 上运行[打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc) | [打开网页](https://calculate-overtime.vercel.app/)，导入快捷指令生成的文件 |
| 手机 App | 在 iOS 或 Android App 里打卡，也可使用桌面小组件 | 打开同一个 App 的「统计」页 |

### 方式一 · iOS 快捷指令打卡，网页统计

适合用 iPhone 打卡、想在手机或电脑浏览器里看月报的人。无需安装加班统计 App。

1. **添加快捷指令。** 在 iPhone 上打开[打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc)，按提示添加到系统的「快捷指令」App。
2. **上下班各运行一次。** 首次打卡后，快捷指令会在 iCloud 云盘的 `Shortcuts` 文件夹中生成 `overtime_log.json`。这就是网页需要的打卡文件，以后每次打卡都会往同一份文件里追加时间。
3. **导入文件看月报。** [打开统计网页](https://calculate-overtime.vercel.app/)，点「导入 JSON」，选择 `iCloud 云盘 → Shortcuts → overtime_log.json`。点月份切换月报，点日期查看当天的打卡时间。

**网页只显示上次导入的记录。** 有新打卡后，重新选择最新的文件即可。找不到文件、想在电脑上查看或需要补录，请看[快捷指令与网页使用说明](docs/WEB.md)。

### 方式二 · 手机 App 打卡和统计

安装对应的 App 后，打卡和统计都在手机上完成，无需手动导入文件。

| 系统 | 下载 | 安装与使用 |
| --- | --- | --- |
| iOS 27 及以上 | [下载 IPA](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.18) | [AltStore 安装、小组件与内置动作](ios/README.md) |
| Android 8.0 及以上 | [下载 APK](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.4.2) | [安装包选择、小组件与快捷打卡](android/README.md) |

- **今天**　上下班时点「记录打卡」，漏打时点「补录」。
- **记录**　按日期或星期查找记录，点开某天可补录或删除单笔打卡。
- **统计**　选择月份查看加班时长、热力图和每周趋势，点右上角分享月报或导出 CSV。

## 加班怎么算

默认下班时间为 **17:30**，可在设置中修改。中国大陆节假日和调休安排优先于星期判断。

| 日期 | 计算方式 | 示例 |
| --- | --- | --- |
| 工作日，含调休上班日 | 从下班时间算到最后一次打卡，提前离开记 0 | 19:00 最后打卡，计 1 小时 30 分 |
| 休息日，含法定假日 | 算第一次到最后一次打卡的间隔，只有一次记 0 | 09:00 和 15:00 打卡，计 6 小时 |

不扣午休，不合并跨午夜记录。手机 App 按北京时间分日，网页按浏览器本地时区分日。详见[计算规则与节假日](docs/DATA_FORMAT.md#计算规则)。

## 备份与换机

**手机 App、快捷指令的 iCloud 文件和网页草稿各自保存，不会自动同步。** 换机或切换打卡方式时，用完整的 JSON 文件转移记录。

1. 快捷指令用户可直接备份 `overtime_log.json`。在网页补录过，请点「导出备份」保存修改。手机 App 用户在「设置 → 备份与恢复」导出完整 JSON。
2. 将文件保存到应用之外，确认可以打开。卸载、换机、换签或清理浏览器数据前务必完成这一步。
3. 在另一端导入 JSON。手机 App 可选择合并或替换，网页会替换当前工作区。CSV 仅供查看月报，不能恢复记录。

[JSON 格式与导入规则](docs/DATA_FORMAT.md) · [开发、测试与打包](docs/DEVELOPMENT.md) · [反馈问题](https://github.com/NiceXHZ/calculate_overtime/issues)

项目采用 [GPL-3.0](LICENSE)。第三方来源与许可见 [Android](android/THIRD_PARTY_NOTICES.md)、[网页](web/THIRD_PARTY_NOTICES.md)和 [iOS 日历资源](ios/App/Holidays)。
