# How the ring is ordered

[简体中文](Ordering.zh-Hans.md) · [Back to zOrbit](../README.md)

The first forward Tab selects the most recently active app other than the one you’re in. The question is what should sit next to it.

## One history, three paths

Imagine twelve apps are open. You visit Notes → Safari → Notes → Safari → zTodo → Messages → Notes. You want to get back to Safari. Count the Tab that opens zOrbit as the first press.

| Smart | Most recent | Fixed positions |
| :---: | :---: | :---: |
| ![Safari at two o’clock in Smart](../Design/Proofs/Order-smart.png) | ![Safari at three o’clock in Most recent](../Design/Proofs/Order-recent.png) | ![Safari seven presses from the start in Fixed positions](../Design/Proofs/Order-fixed.png) |
| **2 presses** | **3 presses** | **7 presses** |

- **Smart** goes from Messages to Safari because you moved from Notes to Safari twice.
- **Most recent** goes from Messages to zTodo, then Safari.
- **Fixed positions** starts on Messages and passes Photos, Xcode, Pages, Finder and Calendar on the way to Safari.

In the fixed layout you would reach Photos in just two presses. If you know your apps by direction, you may prefer that tradeoff. In every mode you can step backward or point directly at an icon.

## What counts as a switch?

The initial order uses the current foreground app and visible window order. After that, actual changes of foreground app update recency, including switches outside zOrbit. Scanning the ring or cancelling does not teach it a new pair.

[Smart order](../Sources/OrbitCore/SwitchOrder.swift) counts transitions in each direction separately. It works as follows.

1. Keep the current app at twelve o’clock and the previous app one step clockwise. If the current app is unavailable, begin with the most recent eligible app.
2. On each transition from A to B, add one to the pair’s decayed weight, capped at 3. After *n* other switches, multiply the previous weight by `2^(-n / 192)`. There is no wall-clock timer.
3. For the remaining apps, number their recency ranks from 1. Each score starts at `1.5 / rank`. Add the pair weight only if it exceeds 1.5. A single visit cannot promote a destination.
4. Sort by descending score, keeping recency for ties. Freeze the [session](../Sources/OrbitCore/SwitchSession.swift) until release or cancellation. Icons, names and activation targets all use that same order.

The [app list](../Sources/zOrbit/ApplicationList.swift) groups processes by app. If several running processes share an app identifier, zOrbit prefers the most recently active instance. If the selected instance exits during a hold, the selection is cancelled.

## What we measured

The following results come from **synthetic paths**, with 12 open apps and 9,600 target choices per row. They show average forward Tab presses, counting the first one. No mouse, reverse key or personal history is involved.

| Switching pattern | Fixed positions | Most recent | Smart |
| --- | ---: | ---: | ---: |
| Alternate between two apps | 1.00 | 1.00 | 1.00 |
| Cycle through three apps | 7.13 | 2.00 | 2.00 |
| Alternate between two work groups | 3.41 | 2.59 | 2.42 |
| Revisit specific pairs | 3.55 | 3.85 | 2.25 |
| Pick uniformly at random | 6.42 | 5.97 | 5.94 |

Recency alone catches the three-app cycle. Learning pairs helps most when the next app depends on where you start. On the repeated-pair path, 83.07% of targets fell within two presses with Smart, 60.33% with Most recent and 61.77% with Fixed positions. Those rates depend on the simulation. With random targets, Smart has little to learn.

### Reproduce the comparison

```sh
mkdir -p Local
make replay > Local/order.csv
diff -u Documentation/OrderReplay.csv Local/order.csv
swift run -c release OrbitStudio ordering Local/OrderProofs --steps
```

The [replay](../Sources/OrbitStudio/OrderReplay.swift) uses 12 and 30 apps. Each scenario runs 32 seeded paths, each with two warm-up choices and 300 measured choices. Every mode sees the same targets. The work-group path alternates groups of four every 30 steps. The pair path chooses a return 44% of the time, a specific partner 46% of the time and a random alternative 10% of the time.

[Full CSV, including 30 apps and two- and three-press rates](OrderReplay.csv)
