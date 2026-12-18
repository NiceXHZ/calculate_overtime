# iOS App 安装与使用

[下载 1.4.18 正式版](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.18) · [更新记录](CHANGELOG.md) · [返回项目首页](../README.md)

在 iPhone 上打卡、补录和查看月报。记录保存在手机上，日常使用无需连接电脑或导入文件。

## 安装前准备

- 一台运行 **iOS 27 或以上版本**的 iPhone。可在「设置 → 通用 → 关于本机」查看系统版本。
- 一台 Mac 或 Windows 电脑、一根数据线和用于签名的 Apple 账户。
- 本指南使用 **AltStore Classic** 安装 IPA。电脑上的 AltServer 负责安装和续签，手机上的 AltStore 用来选择安装包和查看有效期。

如果手机已装好 AltStore Classic，可直接跳到[安装加班统计工具](#安装加班统计工具)。

## 首次安装 AltStore Classic

1. 按电脑系统完成下表中的准备工作，启动 AltServer。
2. 用数据线连接 iPhone，解锁手机。如出现「要信任此电脑吗」，确认是自己的电脑后点「信任」。
3. 在电脑上选中这台 iPhone，开启下表所列的 Wi-Fi 同步选项并应用更改，之后可在同一网络下续签。
4. 点电脑菜单栏或系统托盘的 AltServer 图标，选「Install AltStore」，再选自己的 iPhone。按提示输入 Apple 账户信息，等待手机主屏幕出现 AltStore。
5. 在 iPhone 的「设置 → 通用 → VPN 与设备管理」中找到自己签名使用的开发者账户并信任。进入「设置 → 隐私与安全性 → 开发者模式」，按系统提示开启、重启并确认。
6. 打开 AltStore，按提示登录同一个 Apple 账户。安装期间保持 AltServer 运行，并保持数据线连接或让两台设备连上同一 Wi-Fi。

| 电脑 | 下载与安装 | Wi-Fi 同步 |
| --- | --- | --- |
| Mac | 按 [macOS 官方图文指南](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos)下载 AltServer，移到「应用程序」后打开 | 在访达侧边栏选中 iPhone，在「通用」中勾选连接 Wi-Fi 时显示此 iPhone |
| Windows | 按 [Windows 官方图文指南](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)安装 iTunes 和 AltServer，以管理员身份运行 AltServer | 在 iTunes 中选中 iPhone，在「摘要」中启用通过 Wi-Fi 同步 |

## 安装加班统计工具

1. 用 iPhone 打开[正式版发布页](https://github.com/NiceXHZ/calculate_overtime/releases/tag/ios-v1.4.18)，展开 **Assets**，下载 [overtime-tracker-1.4.18.ipa](https://github.com/NiceXHZ/calculate_overtime/releases/download/ios-v1.4.18/overtime-tracker-1.4.18.ipa)。可在「文件」App 的下载目录找到它。
2. 打开 AltStore 的「My Apps」，点左上角「＋」，选择刚下载的 IPA。
3. 如果出现扩展选项，选择 **Keep App Extensions**，保留主屏幕小组件。等安装进度完成，在主屏幕打开「加班统计工具」。
4. 进入 App 的「设置 → 计算」，确认工作日下班时间。默认是 17:30。在「本机存储」查看存储状态，需要使用小组件时请确认显示「共享存储正常」。

## 每天打卡与查看月报

- **打卡**　上下班时各在「今天」点一次「记录打卡」，核对最近一次打卡时间。App 和小组件在 3 秒内重复打卡只保存一次。
- **补录**　在「今天」点「补录」，选日期和时间后点「保存」。也可以在「记录」里打开某天明细再补录，这时日期固定为当天。
- **纠错**　在「记录」按日期或星期搜索，打开当天明细，确认时间后删除打错的那一笔。
- **月报**　在「统计」里切换月份，点右上角选「分享月报图片」或「导出当月 CSV」。节假日与调休会影响计算，可在「设置」点「更新节假日」。

### 添加主屏幕小组件

先打开一次 App 并完成首次打卡。长按主屏幕空白处，选择「编辑 → 添加小组件」，搜索「加班打卡」或「加班统计工具」，选好尺寸后添加。点组件底部的「打卡」即可记录当前时间。

小号显示最近打卡和当天次数，中号增加本月统计，大号还会列出最近四个有记录的日期。

## 续签、升级与备份

**续签**　免费账户安装的应用通常 7 天到期。到期前让电脑运行 AltServer，手机与电脑连接同一 Wi-Fi 或用数据线连接。在 AltStore 的「My Apps」点「Refresh All」，确认剩余天数已更新。详见 [AltStore 应用管理说明](https://faq.altstore.io/altstore-classic/your-altstore)。

**升级**　先在「设置 → 备份与恢复」点「导出完整 JSON」，把文件保存到 App 之外。下载新版 IPA，沿用原签名账户按上面的安装步骤覆盖安装，保留扩展。打开后核对最近打卡和小组件。

**换机或恢复**　在新手机安装后，将备份文件传到手机，在「设置 → 备份与恢复」点「导入 JSON 备份」。

| 操作 | 对已有记录的影响 |
| --- | --- |
| 合并到本机记录 | 保留本机打卡并加入备份里的记录 |
| 用所选文件替换 | 只保留所选文件中的记录，先导出当前数据 |
| 恢复最近一次有效副本 | 回到最近的有效副本，之后的打卡会丢失。本机最多保留 5 份修改前的副本，卸载后可能丢失 |

## 遇到问题

| 情况 | 处理方式 |
| --- | --- |
| AltStore 找不到 AltServer | 确认电脑端正在运行，手机和电脑在同一网络。仍找不到时用数据线连接，解锁并确认信任 |
| 找不到小组件或小组件没有记录 | 确认安装时保留了扩展，打开一次 App，检查「设置 → 本机存储」。独立存储下 App 可正常打卡，小组件无法读取 |
| 换签后提示原共享容器不可用 | App 会暂停写入。先检查签名账户及共享容器（App Group）。「改用当前存储」不会自动转移旧记录，先确认有备份 |
| 记录损坏或迁移失败 | 先在「备份与恢复」导出原件。迁移失败时可分别导出共享和独立存储的原件。本机记录无法载入时不能合并，可用已核对的备份替换 |

[计算与备份规则](../docs/DATA_FORMAT.md) · [本地开发与验收](../docs/DEVELOPMENT.md#ios)
