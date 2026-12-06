# 兼容性说明

Battery Limiter 通过内嵌的改造版 bclm_loop 直接操作 SMC。不同 macOS 版本和机型的
SMC 键布局不一样，**目前只在开发机验证过**，其他环境请先对照本页。

> 关于版本：原项目 [bclm](https://github.com/zackelia/bclm)（MIT）写的是老的
> `CHWA`/`CH0B`/`CH0C` 键，它的 README 明确写着 **macOS ≥ 15.0 因内核权限限制而
> 失效**（不关 SIP 无法绕过）。bclm_loop 正是为此 fork，改用 `CHTE` 等新键，所以
> **macOS 15.x 是可用的**。上游警告的是 **macOS 26 及以上可能不支持**，且
> 26.4+ 建议直接用系统自带的上限功能。

## 硬性要求

- **Apple Silicon（arm64）**。构建脚本固定 `--arch arm64`，Intel Mac 无法运行。
- **macOS 14.0 及以上**（`LSMinimumSystemVersion`）。更低版本 App 不会启动。
- 需要管理员密码来安装/重装 root LaunchDaemon。
- 构建需要 Swift 6.x + CommandLineTools；运行不要求完整 Xcode。

## 版本 / 模式对照

`operateMode` 是 bclm_loop 自己判断出来的：

- `0`：CH0B + CH0C 软件限制
- `1`：CHTE 软件限制
- `10`：CHWA 旧固件限制
- `11`：`bf*` 新固件限制

| macOS | 充电限制 | 快速放电 | 结论 |
| --- | --- | --- | --- |
| < 14.0 | App 不启动 | — | **不支持** |
| 14.0 – 14.8.0 | CHWA（模式 10，目标固定 80/回差 5）或 CH0B/CH0C（模式 0） | 仅软件模式 + CH0I/CH0J | 按键推断，**未实测** |
| 14.8.1 – 15.6 | 模式 1（CHTE） | 模式 1 + CH0J/CH0I | 按键推断，**未实测** |
| 15.7.x | 模式 1（CHTE） | CH0J | **已实测（15.7.5）** |
| 15.8 – 26.3 | `bf*`（模式 11）或 CHTE/CH0B/CH0C；元数据不匹配会降级到软件模式 | 软件模式 + CH0J/CH0I | 逻辑覆盖，**无设备可实测** |
| 26.4 及以上 | 系统自带充电上限 | 未验证 | **不推荐、不需要**：用 *系统设置 → 电池* 的充电上限即可 |

关于 macOS 26 以后：

- 上游 bclm_loop 的原话是「macOS 26 and above **may not** be supported」——指的是 **26**，不是 15。
- 我们**没有 macOS 26 的设备**，无法验证 26.0–26.3 上 `bf*` 固件接口的行为，所以这一段不承诺、也不建议在没有实测的情况下当作可靠方案。
- **26.4 起苹果自带了充电上限功能**，功能上和本工具的上限部分重复，而且不需要 root、不需要守护进程。唯一的差别是系统功能**没有快速放电**——需要快速放电时本工具仍有价值。
- 26.4+ 上 App 会检测到系统版本并提示优先使用系统设置，但不会阻止你使用（快速放电仍然可用）。

其他补充：

- 固件模式（10/11）**不支持快速放电**，App 会禁用放电开关。
- 没有 CH0J 也没有 CH0I 的机器，充电限制可用，但快速放电不可用。
- 15.8+ 如果 `bfD0` 等键的元数据不匹配，会打印提示并落到软件模式，不会崩溃。

## 搬家 / 重装之后

- **菜单栏 App 搬家**（比如从 `dist/` 拖到 `/Applications`）：不用管。App 启动后会发现
  「开机自启」登录项还指着旧路径，自动把它改到新位置（登录项在 `~/Library/LaunchAgents/`，
  是你自己的文件，不需要密码）。
- **引擎路径失效**（daemon 指向的二进制被移动或删除）：这个需要 root 改
  `/Library/LaunchDaemons/`，App 没法静默做，所以面板会显示「引擎仍指向旧路径」并给出
  一个 **修复** 按钮——点它、输一次密码即可。

## 怎么手动检查
启用引擎后，loop 每 2 秒写一次状态文件：

```sh
cat /var/run/bclm_loop.status.json
```

重点看：

- `operateMode`：0/1 是软件模式，10/11 是固件模式；
- `supportsDischarge`：是否支持快速放电；
- `targetBatteryLevel` / `batteryLevel`：目标与当前电量；
- `updatedAt`：是否在持续更新（超过 10 秒视为过期）。

其他命令：

```sh
sw_vers
uname -m
launchctl print system/com.lslqtz.bclm_loop.plist
```

启用失败、引擎反复重启、或状态文件不出现时，看统一日志：

```sh
log show --last 5m --predicate 'process == "bclm_loop"'
```

## 已有旧安装

如果之前用 Homebrew 或上游版本装过：

```sh
ls -l /Library/LaunchDaemons/com.lslqtz.bclm_loop.plist
```

App 会识别这个 plist。点一次「重装」会 unload 旧服务、写入新 plist，并让 daemon 指向
App 包内的二进制。不需要手动 `launchctl`。

## 报告问题

请附上：

1. `sw_vers` 和 `uname -m`
2. `cat /var/run/bclm_loop.status.json`
3. `launchctl print system/com.lslqtz.bclm_loop.plist`
4. `log show --last 5m --predicate 'process == "bclm_loop"'` 的相关行
5. 面板截图（可选）

不要附序列号、Apple ID、完整用户名路径等个人信息。
