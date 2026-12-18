# 开发、测试与打包

每个命令块均从仓库根目录开始。安装现成版本见[项目首页](../README.md)。

## 网页

需要 Node.js 20 或以上。页面使用原生 HTML、CSS 和 JavaScript。

```sh
npm ci
npm run dev
```

打开 [本地预览](http://127.0.0.1:4173/)。停止预览后运行测试和构建。首次运行浏览器测试前需安装三个浏览器引擎。

```sh
npm test
npx playwright install chromium firefox webkit
npm run test:browser
npm run build
```

[构建脚本](../scripts/build.cjs)会重建 `dist/`，并将主屏幕图标内嵌到 HTML。[Vercel](../vercel.json) 只发布这个目录。测试覆盖范围见[网页回归检查](WEB_REVIEW.md)。

## Android

需要 JDK 21、Android SDK Platform 36 和 Build Tools 35.0.0。设置 `ANDROID_HOME`，或在 `android/local.properties` 写入 `sdk.dir`。Windows 使用 `gradlew.bat`。

```sh
cd android
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
```

通用调试包位于 `android/app/build/outputs/apk/debug/app-universal-debug.apk`。测试报告和渲染截图分别位于 `android/app/build/reports/`、`android/app/build/screenshots/`。发布前按[真机验收清单](../android/docs/DEVICE_CHECKLIST.md)复查。

### 正式签名与发布包

更新已有应用必须沿用原签名。只有首次创建自己的签名时，才在 `android/` 下执行 `python3 scripts/create-release-key.py`。妥善备份生成的两份文件，不要提交到仓库。

- 密钥位于 `~/.local/share/calculate-overtime/signing/release.jks`。
- 默认配置位于 `~/.config/calculate-overtime/release-signing.properties`。也可用 `OVERTIME_SIGNING_PROPERTIES` 指向含 `storeFile`、`storePassword`、`keyAlias`、`keyPassword` 的配置文件。

在 [app/build.gradle.kts](../android/app/build.gradle.kts) 更新 `versionName` 和 `versionCode`，然后构建。

```sh
cd android
./gradlew :app:assembleRelease
python3 scripts/package-release.py
```

未配置签名时生成的未签名 APK 不能直接发布。[打包脚本](../android/scripts/package-release.py)校验签名、非调试标记、包名、版本、ABI 和 16 KB 对齐，在 `android/app/build/release-assets/v<版本>/` 输出 5 个 APK、校验和及包信息。与上版核对证书指纹后再上传，脚本不会自动发布。

## iOS

在安装 Xcode 27 或以上及 XcodeGen 的 Mac 上执行。

```sh
swift test --package-path ios
cd ios
xcodegen generate
open Overtime.xcodeproj
```

版本、Bundle ID 和 `OVERTIME_APP_GROUP` 在 [project.yml](../ios/project.yml) 中配置。App 与小组件使用同一开发团队及 App Group。模拟器测试使用 Overtime scheme。标签栏无法通过可访问性树定位时，可用 `-UITestTab records` 或 `-UITestTab statistics` 直接进入相应页面。

从仓库根目录运行 `ios/scripts/package-ipa.sh`，得到 `ios/build/overtime-tracker-<版本>.ipa`。脚本临时签名以保留共享容器声明，安装时由 AltStore 重新签名。

[iOS IPA 工作流](../.github/workflows/ios-ipa.yml)支持手动触发，也会响应 `ios/**` 或工作流文件本身的推送与拉取请求。它只构建并上传 `overtime-tracker-ios` 工件，核心测试与模拟器测试在本地运行。

### iPhone 验收

- [ ] 保留扩展安装，首次打卡后核对 App 与三种尺寸的小组件是否显示同一份记录。3 秒内连按只保存一次。
- [ ] 切换月份并跨月搜索。单日补录锁定日期，点弹层外保留输入，删除只移除选中的一笔。
- [ ] 断网打卡、查看月报、导出 CSV、保存和分享月报图片。用测试备份验证合并、替换与恢复。
- [ ] 检查深浅色、触感开关、大字、VoiceOver、减少动态效果和横屏。宽屏切回单栏后保留月份和编辑内容。
- [ ] 在测试设备上检查换签、共享容器变化、外部文件提供方及磁盘空间不足时的提示与原件保留。

## 更新内置日历

三端使用同一份 [chinese-days 数据](../ios/App/Holidays/chinese-days.json)。更新时同步 [Android 资源](../android/app/src/main/assets/chinese-days.json)和[网页脚本](../web/chinese-days.js)中的数据，保留来源与许可。检查三端对日期冲突、缺失年份、末年不完整和覆盖范围回退的处理。数据规则见[节假日数据](DATA_FORMAT.md#节假日数据)。
