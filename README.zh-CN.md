# Battery Limiter for macOS

**给 MacBook 的充电封顶**

![Battery Limiter 面板，中英文](docs/images/hero.png)

> Apple Silicon · macOS 14+ · SwiftUI

[![License: GPL-3.0](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

[English README](README.md)

## 功能

- **充电上限 40–80%**——充到你的上限就停住。
- **快速放电**——电源插着也能放到目标电量，到目标自动停。
- **睡前停止充电**——在进入睡眠前先停止充电，合盖过夜也不会冲过上限。
- **阻止休眠**——用 `caffeinate` 防休眠，可设定时。
- **电池健康**——满充容量 / 设计容量、循环次数、电池温度。
- **菜单栏**——一只小猫，放电时奔跑，其余时间静止。
- **开机自启**——可为菜单栏 App 注册登录项（引擎本身已经随系统启动）。
- **中英双语**——默认跟随系统语言，也可在面板里切换。

不联网、无遥测。

## 兼容范围

| macOS | 状态 |
| --- | --- |
| 14.0 – 15.6 | 预期可用，未在真机验证 |
| 15.7.x | **已验证**（15.7.5，软件模式 / CHTE） |
| 15.8 – 26.3 | 逻辑覆盖，但没有 macOS 26 的设备可测 |
| **26.4 及以后** | **不需要**——苹果自带充电上限（*系统设置 → 电池*）。只有快速放电还是本工具独有的。 |

不支持 Intel Mac。完整对照见 [docs/compatibility.md](docs/compatibility.md)。

## 安装


1. 请把 *系统设置 → 电池 → 电池健康* 里的 **优化电池充电** 关掉，否则操作系统和守护进程会抢同一个开关。

2. 需要：Apple Silicon、macOS 14+、Swift 6.x（装 Command Line Tools 就够，不需要完整
Xcode）。

```sh
git clone https://github.com/4Aiur/macos-battery-charge-limit.git
cd macos-battery-charge-limit
bash scripts/build-app.sh
open "dist/Battery Limiter.app"
```

3. 把 App 拖进 `/Applications`，然后在面板里点 **启用引擎** 并输入一次密码。
不提供预编译包——未签名的 App 会被 Gatekeeper 拦，所以大家都自己构建。工具链和
排错见 [docs/building.md](docs/building.md)。

### 高级用法

- App 固定回差 5%：上限 65% 就是充到 65% 停、掉到 60% 再充。想要更宽的区间用 CLI——
启用/重装引擎时会把内置的 `bclm_loop` 软链到 `/usr/local/bin`，所以这条命令直接可用：

```sh
sudo bclm_loop persist 80 30     # 50%–80%
```

- 插着电却不充电时，执行 `sudo smc -k CH0J -w 00` 或重启。

## 卸载

1. 面板里点 **停用**（会解除充电限制）。
2. 退出 App，删掉 `.app`。
3. 清理 CLI 软链和状态文件：

```sh
sudo rm -f /usr/local/bin/bclm_loop /var/run/bclm_loop.status.json
```

## 致谢

- [bclm_loop](https://github.com/lslqtz/bclm_loop)，lslqtz —— **MIT** —— 真正干活的 CLI。
- [bclm](https://github.com/zackelia/bclm)，zackelia —— **MIT** —— bclm_loop 的上游原项目。
- [ChargeWatch](https://github.com/TY-teo/ChargeWatching)，TY-teo —— **MIT** —— 功率遥测
  （瞬时电压×电流、能量守恒，以及用 SMC `AC-W` 判断）沿用了他的思路。
