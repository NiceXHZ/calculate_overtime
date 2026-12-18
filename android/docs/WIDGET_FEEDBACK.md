# Android 快捷打卡反馈

小组件和快捷磁贴共用 [QuickPunchFeedback](../app/src/main/java/com/liu/overtime/widget/QuickPunchFeedback.kt)。保存成功后显示实际时间，并尝试轻震一次。3 秒内重复打卡或保存失败时只显示提示。

## 打卡成功但没有震动

1. 检查「设置 → 桌面与快捷打卡 → 快捷打卡震动」。它独立于 App 内触感和滚轮震动。
2. 检查系统触感、静音、勿扰模式和设备振动能力。系统也可能限制后台震动。
3. 在「今天」或组件上核对最近打卡时间，避免因没有震动而重复操作。

## 系统适配

| Android 版本 | 实现 |
| --- | --- |
| 8–9 | 18 毫秒单次脉冲，按硬件能力设置振幅 |
| 10–11 | 系统 `EFFECT_CLICK` |
| 12 | 优先使用 `VibratorManager.defaultVibrator`，使用触感音频属性 |
| 13 及以上 | 使用 `VibrationAttributes.USAGE_TOUCH` |

[设备验收清单](DEVICE_CHECKLIST.md) · [早期厂商资料与适配调研](https://github.com/NiceXHZ/calculate_overtime/blob/v0.4.0/android/docs/WIDGET_FEEDBACK.md)
