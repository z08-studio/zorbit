<p align="center">
  <img src="Design/Proofs/Icon.png" width="92" alt="">
</p>

<h1 align="center">zOrbit</h1>

<p align="center">
  <strong>一款从老式拨号电话得到灵感的 macOS 应用切换器。</strong><br>
  轻按切回，按住选择。圆盘中央的风景，跟着一天的光线慢慢变化。
</p>

<p align="center">
  <a href="https://github.com/z08-studio/zorbit/releases/download/v1.1.0/zOrbit-1.1.0.dmg"><strong>下载 Mac 版</strong></a> ·
  <a href="https://github.com/z08-studio/zorbit/releases">更新记录</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="Documentation/Images/zOrbit.webp" width="100%" alt="亮边从 Safari 转向 zTodo，再到访达，随后反向转回。按住期间，十二个应用图标都留在原位。">
</p>

## 先试一次

[下载 zOrbit 1.1.0](https://github.com/z08-studio/zorbit/releases/download/v1.1.0/zOrbit-1.1.0.dmg)。支持 **macOS 14 及以上版本**，适用于 Apple 芯片和 Intel Mac。应用和安装包都已用 Developer ID 签名，并通过 Apple 公证。

打开 DMG，把 **zOrbit** 拖进 **Applications（应用程序）**，再从那里启动。打开两个常用应用，轻按一下 <kbd>⌥</kbd> <kbd>Tab</kbd>，圆盘还没出现就能切回上一个应用。

想换到别的应用，就按住 **Option** 不放。每个应用占一格，同一个应用的多个窗口共用一个图标。

| 按住 Option 时 | 会发生什么 |
| --- | --- |
| 按 <kbd>Tab</kbd> 或 <kbd>Shift</kbd> <kbd>Tab</kbd> | 顺时针或逆时针走一格 |
| 把指针移向图标 | 选中图标所在的扇区 |
| 滚动或按 <kbd>Page Up</kbd> / <kbd>Page Down</kbd> | 应用太多时切换到另一页 |
| 松开 Option | 切换到选中的应用 |
| 按 <kbd>Esc</kbd> | 取消，留在原来的应用 |

点屏幕顶部菜单栏里的**轨道图标**，可以打开圆盘、暂停快捷键，或进入设置调整按键和指针选择。也可以[下载离线使用指南](https://github.com/z08-studio/zorbit/releases/download/v1.1.0/zOrbit-1.1.0-guide-zh-Hans.html)，在浏览器里试着切换时间和日期。

## 第二次按 Tab，会去哪儿？

假设你常在「备忘录」里写东西，写到一半就切去 Safari 查资料。刚才你去「信息」里回了一条消息，又回到「备忘录」。这时候第一次按 Tab，仍然能回到「信息」。**智能排序**会记住你经常从「备忘录」切到 Safari，有机会把它排在第二格。

默认模式下，当前应用在十二点钟方向。zOrbit 每次唤起时排好顺序，按住期间图标不会再移动。

| 设置 → 应用排序 | 排列方式 |
| --- | --- |
| **智能排序**（默认） | 第一格留给上一个应用，接下来优先排入常从当前应用切去的目标。刚启动时先按最近使用排列 |
| **最近使用** | 按各个应用最近一次在前台出现的顺序排列 |
| **固定方位** | 只要运行中的应用集合不变，下一次还能在熟悉的方向找到图标 |

[从备忘录到 Safari 的三条路径](Documentation/Ordering.zh-Hans.md) · [查看排序代码](Sources/OrbitCore/SwitchOrder.swift)

## 一天里的三种光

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
- 默认的 **⌥ Tab** 无需辅助功能权限，系统 **⌘ Tab** 照常可用。想用 **⌘ Tab** 唤起 zOrbit，可在设置里选择它，按提示允许辅助功能后重试。暂停或退出即可恢复系统切换器。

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
