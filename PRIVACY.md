# What zOrbit remembers

[简体中文](#简体中文) · [Back to zOrbit](README.md)

zOrbit runs on your Mac without an account. The app contains no analytics, advertising, crash reporting service or network client. It does not ask for screen recording or location permission.

| Data | How it is used | Lifetime |
| --- | --- | --- |
| Running apps | macOS provides app identifiers, processes, names and icons. At launch, zOrbit uses window layer and owner process IDs to seed the order. It does not read window titles, screen pixels or documents. | In memory. Live entries are refreshed as apps appear and exit. |
| Recent apps | Foreground changes put the previous app under the first Tab. | In memory until quit. |
| Smart order | Counts transitions from one app identifier to another, including switches outside zOrbit. The count fades as other switches occur. Hovering and cancelling add no evidence. | In memory until you quit or switch away from Smart. |
| Local date, time and icon color | Draw the landscape, change the daylight and tint the selection. | Computed locally. No location lookup. |
| Preferences | Shortcut, pointer selection, order mode and whether the welcome window has appeared. | In macOS preferences. Login items and Accessibility grants are managed by macOS. |

**Pause shortcut** temporarily releases the shortcut. While zOrbit is running, it can still observe which app is active. Choose **Most recent** or **Fixed positions** to disable pair learning. Quit to stop observation.

The default shortcut uses a macOS hotkey registration. The optional **⌘ Tab** mode needs Accessibility access to handle the system shortcut. Its event tap checks modifier state and virtual key codes for Tab and Esc. It does not convert keystrokes to text, save input or transmit it. [Read the shortcut handler](Sources/zOrbit/ShortcutDriver.swift).

The optional [integration tools](Tests/Integration) can generate synthetic key events, take screenshots of test panels or record a demonstration when explicitly run by a developer. They are separate programs and are never bundled with the app.

## 简体中文

zOrbit 无需账号，在 Mac 本机运行。应用不联网，不发送使用统计，不申请录屏和定位权限。

- **应用列表**来自 macOS，包含应用标识、进程、名称和图标。启动时用可见窗口的层级和所属进程辅助排序，不读取窗口标题、屏幕画面或文档内容。
- **智能排序**会统计你从哪个应用切换到哪个应用，包括通过其他方式完成的切换。它只在内存里保存有方向的计数。旧搭配会逐渐淡出，浏览和取消不会计入。
- **清空记录**可在设置中改用「最近使用」或「固定方位」，这会停止学习并清空搭配。退出应用也会清空最近使用顺序。只暂停快捷键时，zOrbit 仍会接收应用切换通知。
- **偏好设置**会保留快捷键、指针选项、排序方式以及是否已展示欢迎窗口。登录项和辅助功能权限由 macOS 管理。
- **快捷键**默认用系统热键注册。手动选择 ⌘ Tab 才需要辅助功能权限。此模式检查修饰键状态以及 Tab、Esc 的键码，不把按键转换为文字，不保存或发送输入内容。
- **画面**由本地日期、时间和应用图标中的颜色生成。仓库里的截图和录屏工具仅用于开发测试，安装包内没有这些程序。
