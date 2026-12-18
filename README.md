# 加班统计工具

在手机上打卡，按月查看加班时长。已有打卡文件也可以直接用网页统计，无需注册。

| 平台 | 下载或打开 | 使用说明 |
| --- | --- | --- |
| iOS 27 及以上 | [下载 IPA](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.18) | [AltStore 安装、小组件与快捷指令](ios/README.md) |
| Android 8.0 及以上 | [下载 APK](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.4.1) | [选择安装包、升级与快捷打卡](android/README.md) |
| 网页 | [在线使用](https://calculate-overtime.vercel.app/) | [导入、编辑与恢复草稿](docs/WEB.md) |

## 第一次使用

- **手机 App**　打开「今天」，点「记录打卡」。漏打时点「补录」。在「记录」里按日期或星期搜索，点开某天可以补录或删除单笔打卡。
- **网页**　点「体验示例」试用，或选择「新建记录」「导入 JSON」。也可以直接拖入[示例文件](overtime_log.example.json)。
- **月报**　选择月份查看加班时长、热力图和每周趋势。三端均可导出当月 CSV。手机 App 还可在「统计」右上角保存或分享月报图片。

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
