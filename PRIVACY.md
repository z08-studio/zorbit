# What zOrbit remembers

[简体中文](#简体中文) · [Back to zOrbit](README.md)

zOrbit runs on your Mac without an account. The app contains no analytics, advertising, crash reporting service or network client. It does not ask for screen recording or location permission.

| Data | How it is used | Lifetime |
| --- | --- | --- |
| Running apps | macOS provides app identifiers, processes, names and icons. At launch, zOrbit uses window layer and owner process IDs to seed the order. Ordinary app switching does not read window titles. | In memory. Live entries are refreshed as apps appear and exit. |
| Optional window selection | Off by default. With Accessibility access, a visible dial checks ordinary windows of the highlighted app, including its other instances. It checks the app’s main and focused windows, window roles, minimized states and owner processes. Only opening the window list requests titles. Confirming a window can restore and raise it. No screenshots or document contents are requested. | Changing apps or dismissing the dial clears the titles. Confirmation keeps the target until activation completes. Titles never enter the app order or preferences. |
| Chrome windows on other Spaces | If a previously seen window disappears from the list, zOrbit checks its live Accessibility reference against offscreen window bounds, layer and process ID from macOS. | Chrome window references stay in memory for up to five minutes after Chrome was last highlighted. Quitting Chrome or turning off window selection clears them. No titles or window positions are saved. |
| Optional ChatGPT sessions | Off by default. Only when the visible dial highlights ChatGPT, zOrbit uses Accessibility to find recent session buttons, their titles and working indicators in its sidebar. Confirming a row presses the original button. It does not read messages, session files, account tokens or chat databases. | In memory during selection and confirmation only. Titles and status are never logged, saved in preferences or used to rank apps. |
| Recent apps | Foreground changes put the previous app under the first Tab. | In memory until quit. |
| Smart order | Counts transitions from one app identifier to another, including switches outside zOrbit. The count fades as other switches occur. Hovering and cancelling add no evidence. | In memory until you quit or switch away from Smart. |
| Ink Mountains | Draw the bundled paper and landscape. The two ripples use the system appearance for contrast. | The cached artwork contains no app names, icons, window titles or screen pixels. |
| Paper Eclipse | Generate a new fold on each selection, independently of the app identifier. | The dial keeps up to six recent shapes in memory to avoid repetition. |
| Local date, time and icon color | Draw the landscape, change the daylight and tint the selection. | Computed locally. No location lookup. |
| Preferences | Shortcut, pointer, window and ChatGPT session selection, order mode, center artwork and whether the welcome window has appeared. | In macOS preferences. Login items and Accessibility grants are managed by macOS. |

**Pause shortcut** temporarily releases the shortcut. While zOrbit is running, it can still observe which app is active. Choose **Most recent** or **Fixed positions** to disable pair learning. Quit to stop observation.

The default shortcut uses a macOS hotkey registration. The optional **⌘ Tab** mode needs Accessibility access to handle the system shortcut. Its event tap checks modifier state and virtual key codes for Tab and Esc. It does not convert keystrokes to text, save input or transmit it. [Read the shortcut handler](Sources/zOrbit/ShortcutDriver.swift).

The optional [integration tools](Tests/Integration) can generate synthetic key events, take screenshots of test panels or record a demonstration when explicitly run by a developer. They are separate programs and are never bundled with the app.

## 简体中文

zOrbit 无需账号，在 Mac 本机运行。应用不联网，不发送使用统计，不申请录屏和定位权限。

- **应用列表**来自 macOS，包含应用标识、进程、名称和图标。启动时用可见窗口的层级和所属进程辅助排序。普通应用切换不读取窗口标题。
- **选择应用窗口**默认关闭。手动开启且允许辅助功能后，圆盘显示时才会检查所选应用各实例的普通窗口、所属进程、窗口类型、主窗口、焦点窗口和最小化状态。展开窗口列表才读取标题。确认后可以恢复并置前指定窗口。换选应用或关闭圆盘就清除标题，确认时保留目标直到激活操作结束。标题不写入偏好设置，也不参与排序。无需读取屏幕画面或文档内容。
- **其他桌面上的 Chrome 窗口**如果从列表里消失，zOrbit 会用 macOS 提供的屏幕外窗口位置、大小、层级和进程编号，核对之前见过的窗口是否仍然有效。自上次选中 Chrome 起，窗口引用在内存中最多保留五分钟。退出 Chrome 或关闭窗口选择会清除这些引用。不会保存标题或窗口位置。
- **选择 ChatGPT 会话**默认关闭。手动开启并授权后，只有在圆盘中选中 ChatGPT 时，才会通过辅助功能查找侧栏的会话按钮、标题和工作状态。确认时按下对应的原始按钮。zOrbit 不读取消息正文、会话文件、账号令牌或聊天数据库。标题和状态仅在选择和确认期间留在内存，不记录到日志或偏好设置，也不参与应用排序。
- **智能排序**会统计你从哪个应用切换到哪个应用，包括通过其他方式完成的切换。它只在内存里保存有方向的计数。旧搭配会逐渐淡出，浏览和取消不会计入。
- **清空记录**可在设置中改用「最近使用」或「固定方位」，这会停止学习并清空搭配。退出应用也会清空最近使用顺序。只暂停快捷键时，zOrbit 仍会接收应用切换通知。
- **青山入墨**使用随应用附带的纸纹和山景。水纹根据系统深浅外观调整明暗，缓存的底图不含应用名、图标、窗口标题或屏幕内容。
- **纸雕日蚀**在本地生成纸形。圆盘在内存里保留最近至多六个形态以减少重复，纸形与应用标识无关。
- **偏好设置**会保留快捷键、指针、窗口和 ChatGPT 会话选择选项、排序方式、圆心图案以及是否已展示欢迎窗口。登录项和辅助功能权限由 macOS 管理。
- **快捷键**默认用系统热键注册。接管 ⌘ Tab、选择应用窗口与选择 ChatGPT 会话分别开启，共用辅助功能权限。接管模式检查修饰键状态以及 Tab、Esc 的键码，不把按键转换为文字，不保存或发送输入内容。
- **每日风景**根据本地日期和时间改变构图与光线，选中标记会参考应用图标的颜色。仓库里的截图和录屏工具仅用于开发测试，安装包内没有这些程序。
