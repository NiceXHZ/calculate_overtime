# 加班统计工具 · iOS

原生 SwiftUI 应用，最低 iOS 27。使用 iOS 27 的 Liquid Glass 标签栏、工具栏、弹层和打卡按钮，包含更清晰的边框、高光和透明度表现，图标沿用网页端的绿色时钟。支持深浅色、大字体、VoiceOver 和系统「减少动态效果」。打卡、补录与删除提供操作反馈，App 内触感可在「设置」关闭。

- **今天**　按北京时间打卡、查看今日记录与加班概览、撤销本次打卡。
- **记录**　按日期或星期搜索历史记录，补录或删除打卡。
- **统计**　查看月历、当月加班时长、月度一瞥和每周走势，导出 CSV。
- **设置**　调整下班时间、外观和触感，通过「文件」合并导入或导出完整 JSON。
- **主屏幕小组件**　小、中、大三种尺寸，可直接点「打卡」。组件显示保存结果。中号另有今日、本月统计，大号还展示最近四天的打卡时间段。主屏幕是否有震动由系统和设备控制。
- **快捷指令**　在「快捷指令」中搜索「加班统计工具」或「记录打卡」。它与 App 和小组件共用记录和三秒防重复规则。

工作日和休息日的统计口径见[数据格式与规则](../docs/DATA_FORMAT.md)。记录在本机保存；联网只用于更新公开节假日数据。旧版快捷指令保存到 iCloud Drive 的 JSON 可以手动导入，导入后使用 App 内置的快捷指令动作继续打卡。

## GitHub Actions 与 AltStore Classic

将代码推到 GitHub 后，`iOS IPA` 工作流会运行共享逻辑测试，在 macOS 上构建，并上传 `overtime-tracker-ios` artifact（内含带版本号的 IPA）。也可以在 Actions 中手动运行该工作流。下载并解压 artifact，再从 AltStore Classic 的「My Apps」导入其中的 IPA。出现扩展选项时选择 **Keep App Extensions** 以保留小组件。

包内的 App 和小组件均声明同一个 App Group，打包时先用临时签名保留这项能力，安装时由 AltStore 用你的账号重新签名。程序会识别 AltStore 写入的 App Group。签名环境无法提供共享容器时，App 和快捷指令可以使用 App 私有存储，小组件会提示「记录不可用」。重新安装或更换签名账号前先导出 JSON 备份。

## 本地开发

在装有 Xcode 27 或以上及 XcodeGen 的 Mac 上，从仓库根目录运行：

```sh
swift test --package-path ios
cd ios
xcodegen generate
open Overtime.xcodeproj
```

自己在 Xcode 签名时，为 App 和小组件配置同一开发团队及 App Group。可在 `project.yml` 调整 bundle ID 和 `OVERTIME_APP_GROUP`。从仓库根目录执行 `ios/scripts/package-ipa.sh` 可生成 AltStore 包。生成的 Xcode 工程和 IPA 位于忽略目录或路径中。

### iPhone 验收

1. 通过 AltStore 安装并保留扩展，首次启动后添加主屏幕小组件。
2. 分别在 App、主屏幕小组件和「快捷指令」打卡，确认三处读取同一份记录，三秒内重复操作只保存一次。
3. 验证小组件按下状态、成功／重复提示、最近打卡时间刷新，以及 App 触感开关和撤销反馈。当天有多笔记录时，从日明细删除中间一笔，确认列表只移除选中的时间，删除确认浮层出现时弹层高度保持不变。
4. 断网测试打卡、补录和统计，通过「文件」导入原来的 JSON，再导出备份检查记录。
5. 检查统计页的「月度一瞥」「最多的一天」和固定黄金比例高度的日明细弹层，再复核深浅色、大字体、VoiceOver、小屏幕和「减少动态效果」下的显示与操作。
