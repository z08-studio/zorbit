# Designing the dial

[简体中文](#简体中文) · [Back to zOrbit](../README.md)

A rotary telephone gives your finger a sequence of evenly spaced stops. zOrbit borrows that rhythm. Every Tab moves one stop. The icons stay upright as the light moves around them.

## Follow the light

Look from the center toward the selected app. A crescent on the edge of the landscape and a shorter arc inside the ring point in the same direction. The app name sits low in the picture so your eye can check the selection without leaving the center.

The three studies below use the same twelve icons, time of day and selected app. The lower row removes color.

![Three native studies with matching grayscale comparisons. A printed sunset, an engraved orbit and a glass lens.](Studies/Comparison.png)

We kept the landscape from the first study and the directional highlight from the lens. At switching speed, the unbroken dark area behind the name mattered more than the fine engraved lines. The crescent is drawn on a separate layer. During a short move it travels for about 105 milliseconds while the selected icon and name update immediately. Reduce Motion skips that interpolation.

## Ink Mountains

In the default artwork, the mountain print stays still. [Ink Mountains](../Sources/OrbitKit/InkMountains.swift) caches the teal paper and the print at the current dial size. The icons, focus mark, app name and session list stay independent of that image.

[Two ripples](../Sources/OrbitKit/Ripples.swift) move outward over about two seconds. A new choice replaces the previous pair. The ripples share one texture, have no hit targets and stop when the session list opens. Reduce Motion keeps the dial still.

## Paper Eclipse

This center is cut from an amber sheet, a folded indigo disc and four ridges. Each time the highlighted app changes, [PaperMotion](../Sources/OrbitCore/Paper.swift) chooses a new fold and checks that the sun, sky and dark disc remain visible. The last six folds guide the next choice. Returning to an app can give it a different silhouette.

[CutPaper](../Sources/OrbitKit/CutPaper.swift) projects the folded cap around its crease and draws the shadow beneath it. The layers settle in about half a second. Pressing Tab again preserves their position and velocity. A session list settles the paper immediately. Reduce Motion keeps the shape changes and skips the animation.

## Daily Landscape

<p align="center">
  <img src="Proofs/Dusk.png" width="31%" alt="A low sun behind two hills">
  <img src="Proofs/Tomorrow.png" width="31%" alt="A sun reflected in an inlet the following evening">
  <img src="Proofs/Eclipse.png" width="31%" alt="An eclipse over the horizon on the third evening">
</p>

Same app, same time, three dates. [Edition](../Sources/OrbitCore/Edition.swift) sets the colors and deterministic seed. [Artwork](../Sources/OrbitKit/Artwork.swift) draws the layers, grain and app-specific marks locally. The landscape is cached separately from the selection.

The ring grows with the number of open apps. Its diameter is limited to **520 pt** or **65% of the shorter usable screen dimension**, whichever is smaller. The remaining icons go onto balanced pages. [Six apps](Proofs/Six.png) · [Thirty apps](Proofs/Thirty.png) · [Geometry and hit testing](../Sources/OrbitCore/OrbitLayout.swift)

## Try a variation

Run `make preview`. Press P to cycle through the three artworks, S to change the number of apps, T to advance the time, D to change the date, or Tab to move. The preview uses a fixed roster so you can compare the artwork. It never activates another app.

For sample renders in a separate directory, run the following commands from the repository root. Available system icons vary across Macs.

```sh
swift run -c release OrbitStudio ink Local/InkProofs --system-only
swift run -c release OrbitStudio proofs Local/Proofs --system-only
swift run -c release OrbitStudio studies Local/Studies --system-only
swift run -c release OrbitStudio ordering Local/Ordering --steps
```

The README animation uses the native dial renderer over an illustrated background. It shows a sample desktop with no personal windows. The images in this directory are design examples. The running app draws its own scene.

## 简体中文

老式拨号电话上，每个指孔的间隔都一样。zOrbit 借用了这种节奏。按一次 Tab，选择走一格。按住期间，图标留在原处，亮边指向新的目标。

最初的三个方向分别是日蚀版画、轨道蚀刻和光学透镜。上面的对照图用了同一批应用、同一个时刻和同一个选中项。把颜色拿掉后，版画里应用名称下方的暗色留白仍然很清楚。最后保留了它的风景，再借用透镜方案里会指向目标的亮边。

圆心边缘那弯亮光和图标内侧的短弧指向同一个方向。按键时名称和选中框立即更新，亮边用约 105 毫秒跟上。系统开启「减少动态效果」后，亮边也直接到位。

默认的「青山入墨」把山景固定在圆心，图标下方的纸纹从青绿过渡到深蓝。圆盘出现或选中另一个应用时，两道同心水纹缓缓向外散开，约两秒后消失。连按时只保留最后一组水纹，打开会话列表或开启「减少动态效果」后水纹停止。

「纸雕日蚀」在每次换选应用时重新安排日蚀、折边和山脊。它会参考最近六个纸形来减少重复。连按时，纸层从当前位置顺势转向，约半秒后停稳。打开会话列表或开启「减少动态效果」时，纸层立即到位。

「每日风景」的三张圆盘图，都是傍晚 18:40 选中 Safari 的样子。不同日期出现了山脊、水面和日蚀。画面由本机代码绘制。圆盘外径上限是 520 pt 和可用屏幕短边 65% 中较小的那个值，图标放不下时自动分页。

运行 `make preview` 进入独立预览。P 切换圆心图案，S 改变应用数量，T 调整时间，D 更换日期，Tab 切换目标，Esc 退出。预览不会改变其他应用的前台状态。
