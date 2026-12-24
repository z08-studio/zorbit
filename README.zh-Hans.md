<p align="center">
  <img src="Design/Proofs/Icon.png" width="92" alt="">
</p>

<h1 align="center">zOrbit</h1>

<p align="center">
  <strong>一款从老式拨号电话得到灵感的 macOS 应用切换器。</strong><br>
  轻按切回，按住选择。沿圆环选应用，在圆心切换窗口或 ChatGPT 会话。
</p>

<p align="center">
  <a href="https://github.com/z08-studio/zorbit/releases/download/v1.5.0/zOrbit-1.5.0-macOS.zip"><strong>下载 Mac 版</strong></a> ·
  <a href="https://github.com/z08-studio/zorbit/releases">更新记录</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="Documentation/Images/zOrbit.webp" width="100%" alt="从 Safari 切到 zTodo 再切回。两圈水纹沿青色圆环向外散开，圆心的山景保持不动。">
</p>

## 先试一次

[下载 zOrbit 1.5.0](https://github.com/z08-studio/zorbit/releases/download/v1.5.0/zOrbit-1.5.0-macOS.zip)。支持 **macOS 14 及以上版本**，适用于 Apple 芯片和 Intel Mac。ZIP 中的应用已用 Developer ID 签名，并通过 Apple 公证。

解压 ZIP，把 **zOrbit** 拖进 **Applications（应用程序）**，再从那里启动。升级时先退出旧版，原有设置会保留。打开两个常用应用，轻按一下 <kbd>⌥</kbd> <kbd>Tab</kbd>，圆盘还没出现就能切回上一个应用。

想换到别的应用，就按住 **Option** 不放。每个应用占一格，同一个应用的多个窗口共用一个图标。

| 按住 Option 时 | 会发生什么 |
| --- | --- |
| 按 <kbd>Tab</kbd> 或 <kbd>Shift</kbd> <kbd>Tab</kbd> | 顺时针或逆时针走一格 |
| 把指针移向图标 | 选中图标所在的扇区 |
| 滚动或按 <kbd>Page Up</kbd> / <kbd>Page Down</kbd> | 应用太多时切换到另一页 |
| 松开 Option | 切换到选中的应用 |
| 按 <kbd>Esc</kbd> | 取消，留在原来的应用 |

点屏幕顶部菜单栏里的**轨道图标**，可以打开圆盘、暂停快捷键，或进入设置调整按键和指针选择。也可以[下载离线使用指南](https://github.com/z08-studio/zorbit/releases/download/v1.5.0/zOrbit-1.5.0-guide-zh-Hans.html)，在浏览器里看水纹动效，对比三种圆心图案。

## 青山入墨

默认使用「青山入墨」。按住 Option，轻按 Tab。选中框立即移到下一个图标，圆心的山景保持不动，两圈水纹在约两秒内向外散去。连按时只保留最后一组水纹。展开窗口列表或启用 macOS「减少动态效果」后，水纹会停下。

在「设置 → 圆心图案」里也可以选择「纸雕日蚀」或「每日风景」。升级时会保留你之前手动选择的图案。

## 纸雕日蚀

按住 Option，用 Tab 从 Safari 走到下一个应用，再按 Shift Tab 回到 Safari。图标还在原位，圆心的日蚀、折边和山脊已经换了形状。连按时，纸层会顺着当前的动作继续折叠。展开窗口列表时，画面会停稳，方便读标题。

打开 macOS 的「减少动态效果」后，纸形会直接切换。

## 同一个应用开了好几个窗口

**默认关闭。** 在「设置 → 选择应用窗口」中开启，并允许 zOrbit 使用 macOS 辅助功能。未授权时仍能照常切换应用。

比如 Safari 有三个窗口。按住 Option，用 Tab 选到 Safari，应用名下方会显示窗口数。直接松手仍会回到 Safari。想去另一个窗口，可以这样选。

<p align="center">
  <img src="Design/Proofs/WindowSelection.png" width="792" alt="Safari 一直只占一格。左图显示三个窗口，右图展开了窗口列表，第二个窗口已选中。">
</p>

- 按 **↑ 或 ↓** 从主窗口向前或向后选。只有两个窗口时，按一次就能选到另一个。也可以在圆心滚动。
- 点击窗口数展开列表，点标题直接切换。开启指针选择时，也可指向一行后松开 Option。带减号的窗口已最小化，选中确认后会尝试恢复。
- **Tab、Shift Tab、← 和 →** 继续选择应用。按 **Esc** 取消整次切换。轻按快切和应用排序保持原样。

圆盘只列出应用通过辅助功能提供的普通窗口。同一应用的多个实例仍共用一个图标。窗口列表不逐个列出浏览器标签页。

为了找回其他桌面上的窗口，zOrbit 也会检查应用的主窗口和焦点窗口。如果 Chrome 不再列出某个窗口，zOrbit 可以在五分钟内重新核验[之前识别到的窗口](PRIVACY.md#简体中文)。Chrome 从未提供过的窗口仍可能无法显示。

想用示例窗口试手感，可以从源码运行下面的预览，无需授权。

```sh
swift run -c release OrbitStudio interactive --windows
```

## 在 ChatGPT 里切换会话

**默认关闭。** 在「设置 → 选择 ChatGPT 会话」中开启，并允许 zOrbit 使用辅助功能。请保持 ChatGPT 桌面端的侧栏展开。会话选择和窗口选择可以分别开启。

<p align="center">
  <img src="Design/Proofs/SessionSelection.png" width="792" alt="ChatGPT 显示五条示例会话。按下方向键后，选中了带波形标记的运行中任务 Run tests。">
</p>

按住 **Option**，选中 ChatGPT，按一下 **↓** 选中第一条运行中的任务。没有运行中的任务时，第一条是最近的会话。波形代表运行中的任务，气泡代表普通会话。如果同时开启窗口选择，多个原生窗口会排在会话之后，用窗口图标标记。

用 **↑ ↓** 或在圆心滚动选择，松开 Option 确认，也可以直接点标题。按 **Esc** 取消。只选中 ChatGPT 就松手，仍按原来的方式切换应用。

每次选中 ChatGPT 时，zOrbit 从当前侧栏列出至多八条会话，包括 Codex 任务。列表在这次选择期间保持不变。此功能依赖桌面端提供的辅助功能结构。侧栏不可用时，应用和窗口仍可正常切换。

## 第二次按 Tab，会去哪儿？

假设你常在「备忘录」里写东西，写到一半就切去 Safari 查资料。刚才你去「信息」里回了一条消息，又回到「备忘录」。这时候第一次按 Tab，仍然能回到「信息」。**智能排序**会记住你经常从「备忘录」切到 Safari，有机会把它排在第二格。

默认模式下，当前应用在十二点钟方向。zOrbit 每次唤起时排好顺序，按住期间图标不会再移动。

| 设置 → 应用排序 | 排列方式 |
| --- | --- |
| **智能排序**（默认） | 第一格留给上一个应用，接下来优先排入常从当前应用切去的目标。刚启动时先按最近使用排列 |
| **最近使用** | 按各个应用最近一次在前台出现的顺序排列 |
| **固定方位** | 只要运行中的应用集合不变，下一次还能在熟悉的方向找到图标 |

[从备忘录到 Safari 的三条路径](Documentation/Ordering.zh-Hans.md) · [查看排序代码](Sources/OrbitCore/SwitchOrder.swift)

## 每日风景里的三种光

<p align="center">
  <img src="Design/Proofs/Morning.png" width="31%" alt="06:52，晨雾里的远山，选中 Safari">
  <img src="Design/Proofs/Dusk.png" width="31%" alt="18:40，朱红的落日沉进山谷，选中 Safari">
  <img src="Design/Proofs/Midnight.png" width="31%" alt="23:35，靛蓝色山脊上方的月亮，选中 Safari">
</p>

**06:52、18:40 和 23:35**，山还是那座山。日期决定构图，时间改变光线，选中的应用图标为画面添上一点颜色。顺着圆心边缘那弯亮光看过去，就知道松手后会切到哪里。

[看看圆盘是怎样设计出来的](Design/README.md#简体中文)

## 隐私和快捷键

- zOrbit 在本机运行，无需账号、联网、定位或录屏，不发送使用统计。
- 只有真正切换应用才会更新常用搭配。浏览图标、按 Esc 取消都不会记一次。搭配记录只在内存里，切换排序模式或退出 zOrbit 就会清空。
- 默认的 **⌥ Tab** 无需辅助功能权限，系统 **⌘ Tab** 照常可用。选择应用窗口、选择 ChatGPT 会话和接管 **⌘ Tab** 分别开启，共用辅助功能权限。开启窗口选择后，只有展开列表才会读取窗口标题。暂停或退出可恢复系统切换器。

[查看 zOrbit 读取和保存的数据](PRIVACY.md#简体中文)

## 从源码运行

需要 macOS 和带有 Swift 6 工具链的 Xcode。应用本身没有第三方运行时依赖。

```sh
git clone https://github.com/z08-studio/zorbit.git
cd zorbit
make test
make run
```

[参与开发与打包](CONTRIBUTING.md) · [反馈问题](https://github.com/z08-studio/zorbit/issues/new) · [报告安全问题](SECURITY.md)

[MIT 许可证](LICENSE) · [素材说明](NOTICE.md) · [z08 studio](https://github.com/z08-studio) 出品
