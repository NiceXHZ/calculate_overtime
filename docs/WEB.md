# 网页版使用说明

[打开网页](https://calculate-overtime.vercel.app/) · [返回项目首页](../README.md)

## 用 iPhone 打卡，在网页看月报

无需安装加班统计 App。

1. **首次设置**　在 iPhone 上[添加打卡快捷指令](https://www.icloud.com/shortcuts/1d4ad7c1eae14dbb964682359b14b8fc)。
2. **上下班打卡**　每次运行快捷指令，当前时间都会追加到 `iCloud Drive/Shortcuts/overtime_log.json`。
3. **查看月报**　打开网页，点「导入 JSON」，选择上面的文件。点月份切换月报，点热力图上的日期查看明细。

**网页不会自动读取新打卡。** 下次查看时，点「导入 JSON」或「更换文件」，重新选择最新的文件。导入会替换当前记录，有修改请先导出备份。

## 补录与保存

点日期，选「补录这一天」添加时间。也可以删除单笔或整天的记录，最近一次修改可撤销。

- **保存全部记录**　点「导出备份」下载完整 JSON。网页只在当前浏览器暂存草稿，不会改写 iCloud 原文件。
- **让快捷指令接着写入**　先备份原文件，核对导出的 JSON 是否包含最新打卡，再用它替换 `Shortcuts` 文件夹中的 `overtime_log.json`。
- **只要当月报表**　点「导出 CSV」，用表格软件打开。CSV 不能用于恢复记录。

## 其他用法

- 不用快捷指令也能使用网页。点「体验示例」试用，点「新建记录」手动补录，或直接拖入[示例 JSON](../overtime_log.example.json)。
- 在「偏好设置」修改下班时间或刷新节假日安排。网页按浏览器本地时区分日，详见[计算规则](DATA_FORMAT.md#计算规则)。
- 在 Safari 中点「分享 → 添加到主屏幕」可快速打开网页。离线使用时，下载并解压源码，保留同级的 `web/` 目录，打开 `index.html`。

[开发与部署](DEVELOPMENT.md#网页) · [回归检查](WEB_REVIEW.md) · [第三方许可](../web/THIRD_PARTY_NOTICES.md)
