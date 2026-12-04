# 加班统计工具 / 加班打卡

记录出勤时间，按工作日、周末、法定节假日与调休规则计算加班时长。

网页端提供月报、热力图与打卡编辑。原生 iOS「加班统计工具」和 Android「加班打卡」支持一键打卡、桌面组件和按月查看。记录保存在本机，通过 JSON 文件在各端手动导入导出。

| 使用方式 | 入口 | 要求 |
| --- | --- | --- |
| iOS 正式版 | [下载 1.4.8 IPA](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.8) | iOS 27 及以上，使用 AltStore Classic 安装 |
| Android 应用 | [下载 0.3.6 APK](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.3.6) | Android 8.0 及以上 |
| 网页工具 | [在线使用](https://calculate-overtime.vercel.app/) | 现代浏览器，无需安装 |
| 独立 iOS 快捷指令 | [安装打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc) | 写入 iCloud Drive 的 JSON，可手动导入各端 |

版本详情见 [iOS 更新记录](ios/CHANGELOG.md)与 [Android 使用说明](android/README.md)。

[下载与安装](#下载与安装) · [主要功能](#主要功能) · [开始使用](#开始使用) · [计算与数据](#计算与数据) · [开发与验证](#开发与验证)

## 下载与安装

### 原生 iOS

1. 正式版在发布页的 **Assets** 中下载 `overtime-tracker-1.4.8.ipa`。[1.4.8 正式版](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.8)
2. 在 AltStore Classic 的「My Apps」导入 IPA。出现扩展选项时选 **Keep App Extensions**，以便添加主屏幕小组件。
3. 安装后打开 App。可在主屏幕添加小组件，也可在「快捷指令」中添加「记录打卡」动作。重装或更换签名账号前，先从设置导出完整 JSON。

**1.4.10（build 26）** 已提供试用包。登录 GitHub，下载构建工件 `overtime-tracker-ios`，解压得到 `overtime-tracker-1.4.10.ipa`，再按上面的步骤导入 AltStore。[试用包与安装说明](ios/README.md#安装包与试用包)

### Android

1. 打开 [Android 发布页](https://github.com/NiceXHZ/calculate_overtime/releases/tag/v0.3.6)。
2. 展开该版本的 **Assets**，下载以 `.apk` 结尾的正式安装包，例如 `overtime-checkin-0.3.6-arm64-v8a.apk`。`Source code (zip)` 和 `Source code (tar.gz)` 是源码，不能直接安装到手机。
   常见手机选 `arm64-v8a`；模拟器按其 Android 系统架构选 `x86_64` / `x86`；不确定时选 `universal`。每个 APK 都可单独安装，详细对照见 [安装包平台](android/README.md#安装包平台)。
3. 在手机打开 APK。若系统提示安装权限，按提示允许当前浏览器或文件管理器安装此应用，再完成安装。
4. 打开「加班打卡」，即可直接记录，无需先创建文件或注册账号。

同一正式签名的版本可以覆盖升级并保留数据。若此前安装的是 debug 调试版，切换正式版前需要先**导出完整 JSON 备份**，再卸载调试版、安装正式版并导入。签名不同的安装包不能直接覆盖。

源码提交不包含 APK 或签名密钥，正式安装包通过 Release 附件提供。更多使用方法见 [Android 说明](android/README.md)。

### 网页与独立 iOS 快捷指令

网页可直接[在线打开](https://calculate-overtime.vercel.app/)，也可下载源码后用浏览器打开 `index.html`。

iPhone / iPad 可在 Safari 中打开在线网页，通过分享菜单选择「添加到主屏幕」，以「加班统计工具」独立窗口使用。桌面图标采用与网页一致的绿色时钟。已添加的旧入口若仍显示旧名称或图标，先导出 JSON 备份，再移除旧入口、重新添加。

独立的 iOS [打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc)每次运行会将当前时间追加到 `iCloud Drive/Shortcuts/overtime_log.json`，随后可将该文件导入网页、iOS 或 Android。原生 iOS 应用内的同名动作直接记入应用资料。

## 主要功能

- **日常记录**：iOS 和 Android 支持一键打卡、今日时间线、补录与撤销。手机 App 与各自的系统快捷入口共用 **3 秒**防重复逻辑。
- **应用图标快捷入口**：更新后打开应用一次，在支持的桌面长按「加班打卡」图标，即可直接记录打卡、补录或查看记录；也可按桌面支持情况拖出独立快捷图标。
- **桌面快捷操作**：iOS 提供小、中、大三种主屏幕小组件和快捷指令打卡。Android 提供六种小组件、快捷磁贴和应用图标快捷入口。
- **按月统计**：各端均支持跨月查看、自定义下班时间、月历热力图与 CSV 导出。iOS 还可生成月报图片，存到照片或通过系统分享。
- **备份与互通**：各端都可导入导出 JSON。网页提供撤销和草稿恢复，iOS 和 Android 支持合并导入，Android 还可恢复最近副本。
- **清晰的玻璃界面**：iOS 使用系统 Liquid Glass，网页提供可关闭的玻璃与折射效果，Android 提供玻璃弹层与日期、时间滚轮。

## 开始使用

### iOS：打卡、统计与分享

1. 在「今天」轻点「记录打卡」。下方按时段显示当天明细，时间使用北京时间 12 小时制。
2. 在「记录」按月翻阅或搜索全部历史，点日期进入明细，可以补录或删除一笔。
3. 在「统计」切换月份，从右上角预览并分享月报图片，或导出当月 CSV。在「设置」备份全部记录用的格式是 JSON。
4. 在主屏幕添加「加班打卡」小组件，或从「快捷指令」添加本 App 的打卡动作。

### Android：记录与查看

1. 在「今天」轻点「记录打卡」，当天时间线会自动更新。
2. 漏记时，在「今天」或「记录」中选择补卡，滚轮选好实际日期与时间后保存。
3. 在「统计」查看月度结果；需要时，在设置修改工作日下班时间，默认 **17:30**。
4. 长按桌面添加「加班打卡」小组件，选择适合的尺寸；也可在系统快捷设置中添加打卡磁贴。
5. 在「设置」定期导出完整 JSON，保存到应用之外的位置。

Android 首次启动会自动创建本地记录文件。完整操作说明、组件尺寸与反馈设置见 [Android 使用说明](android/README.md)。

### 网页：导入、计算与编辑

1. 打开[网页工具](https://calculate-overtime.vercel.app/)，选择「导入 JSON」，或点击「体验示例」「新建记录」。支持拖放文件。
2. 导入后自动统计：优先显示本月，本月无记录时显示最新的有记录月份；用月份控件切换历史月份。
3. 点按热力图中的日期查看打卡，选择「补录这一天」补上遗漏；删除需要确认，最近一次更改可以撤销。
4. 在「偏好设置」调整外观、玻璃效果和工作日下班时间；在明细中筛选记录、导出当前月 CSV。
5. 点击底部「导出备份」，保存包含所有月份、额外字段和毫秒的完整 JSON。

更改会尝试暂存到当前浏览器，下次打开可选择恢复草稿；私密浏览、容量不足或清理网站数据可能使草稿不可用，界面会提示。**网页不会覆盖原文件，浏览器草稿不能替代独立 JSON 备份。** iOS 快捷指令使用的原文件也需要自行替换。

详细规则与兼容性见 [网页使用与开发说明](docs/WEB.md)，本次验证范围与结果见 [网页复查记录](docs/WEB_REVIEW.md)。

## 计算与数据

| 日期类型 | 加班时长 |
| --- | --- |
| 工作日，包括周末调休上班日 | 最后一次打卡晚于下班时间时，计算下班时间至该次打卡的间隔 |
| 周末、法定节假日等休息日 | 至少两次打卡时取首末间隔，只有一次时为 0 |

- 节假日与调休规则优先于星期判断；不扣午休，不自动配对上下班，不合并跨午夜记录。
- 默认下班时间为 **17:30**，可在各自设置中修改。网页使用浏览器本地时区，iOS 和 Android 固定按北京时间 `Asia/Shanghai` 分组。对比结果前请确认时区及下班时间一致。
- 打卡数据不上传服务器。各端会联网获取公开节假日数据，网络失败时沿用已有安排，缺少该年数据时按星期计算。
- 各端通过手动导入导出 JSON 互通，**不会自动同步**。备份文件是导出时的数据快照，不会随以后的打卡自动更新。
- 原生应用的记录保存在本机，换机、卸载或更换 iOS 签名账号前请先导出完整备份。

JSON 示例、兼容格式、导入合并与节假日缓存细节见 [数据格式与规则](docs/DATA_FORMAT.md)。

## 开发与验证

网页使用原生 HTML / CSS / JavaScript，无运行时框架依赖；整个目录可以直接打开 `index.html`。使用 Node.js 20 或更高版本进行开发、构建和测试：

```bash
npm ci
npm run dev                 # 本地预览
npm test                    # 数据、计算和状态回归
npx playwright install      # 首次安装浏览器测试引擎
npm run test:browser         # Chromium / Firefox / WebKit
npm run build               # 生成可部署的 dist/
```

Vercel 使用仓库内 `vercel.json` 的构建命令和 `dist/` 输出；静态产物只包含网页及其资源。

Android 配置 JDK 21 与 Android SDK 36 后，在仓库根目录执行：

```bash
./android/gradlew -p android :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
```

签名、正式包构建与输出位置见 [Android 构建说明](android/README.md#从源码构建)，设备检查项见 [验收清单](android/docs/DEVICE_CHECKLIST.md)。自动化检查结果见 [代码与构建复查记录](android/docs/CODE_REVIEW.md)，覆盖网页、Android 逻辑与界面；真实设备上的 GPU 效果、触感与桌面行为仍需设备检查。

iOS 使用 SwiftUI 与 WidgetKit。在装好 Xcode 27 或以上和 XcodeGen 的 Mac 上，从仓库根目录运行 `swift test --package-path ios`；在 `ios/` 运行 `xcodegen generate` 后可打开工程。GitHub Actions 的 `iOS IPA` 工作流负责构建、打包及上传 IPA。见 [iOS 构建与验证](ios/README.md#本地开发)。

```text
index.html                 网页结构与无障碍标记
web/                       网页样式、计算、交互、玻璃效果及内置节假日
scripts/                   静态构建与本地预览工具
overtime_log.example.json  公开示例数据
docs/                      通用数据格式与规则
tests/                     网页回归测试
android/                   Android 工程、资源、测试与详细说明
ios/                       iOS、WidgetKit、App Intents、测试与打包脚本
LICENSE                    GPL-3.0 许可证
```

## 许可证

项目采用 [GNU GPL-3.0](LICENSE)。网页的设计参考与节假日来源见 [网页第三方说明](web/THIRD_PARTY_NOTICES.md)，Android 组件来源见 [Android 第三方说明](android/THIRD_PARTY_NOTICES.md)。
