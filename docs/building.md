# 构建方式（本机已验证）

## 环境

| 项 | 值 |
| --- | --- |
| 机器 | Apple Silicon（arm64） |
| macOS | 15.7.5 |
| Swift | Apple Swift 6.2.3（`swiftlang-6.2.3.3.21 clang-1700.6.3.2`） |
| 工具链 | `/Library/Developer/CommandLineTools`（只有 CLT，没有 Xcode） |
| SDK | `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk` → `MacOSX26.2.sdk` |
| 部署目标 | macOS 14.0（App）/ 15.0（CLI 默认 target） |
| 环境变量 | 不设置 `SDKROOT` / `DEVELOPER_DIR` / `TOOLCHAINS` |

macOS 15.7.5 搭配 26.2 SDK 是正常的：SDK 可以比系统新，只要编译器和 SDK 来自同一套
CommandLineTools。**不需要完整 Xcode，也不需要 `xcodebuild`。**

## 常用命令

在仓库根目录（`macos-battery-charge-limit/`）：

```sh
# 1. GUI（release，显式 arm64）
swift build -c release --disable-sandbox --arch arm64

# 2. 自测（plist / launchctl / 状态文件 / 放电策略 / 喷焰参数）
swift run battery-limiter-core-selftest

# 3. vendored bclm_loop（独立包，产物进 .build/vendor-bclm）
swift build --package-path vendor/bclm_loop --scratch-path .build/vendor-bclm \
  -c release --disable-sandbox --arch arm64

# 4. 组装 .app（构建 GUI + CLI，内嵌二进制，ad-hoc 签名）
bash scripts/build-app.sh
open "dist/Battery Limiter.app"

# 5. 菜单栏图标预览（不依赖菜单栏空位）
swift run battery-limiter-preview

# 6. 验证语言切换后下拉菜单会重建（SwiftUI 会缓存 AppKit 菜单）
swift run battery-limiter-language-check

# 7. 本机验证 bclm_loop 的元数据降级逻辑 + XCTest typecheck
bash tools/bclm-loop-verify/run.sh
```

`--disable-sandbox` 是必需的：SwiftPM 的构建沙箱在只有 CLT 的环境里可能无法写
`~/.cache/clang/ModuleCache`，导致看似“工具链/SDK 不匹配”的连锁报错。
`--arch arm64` 显式指定架构，避免 Rosetta 或交叉构建干扰。

## 排错：SDK is not supported by the compiler

先在**同一个 shell**里跑这组命令：

```sh
which -a swift
swift --version
xcode-select -p
xcrun --show-sdk-path
xcrun --show-sdk-version
swift -print-target-info
env | grep -E 'SDK|DEVELOPER|TOOLCHAIN'
```

正常应看到：

```
/usr/bin/swift
Apple Swift version 6.2.3 (...)
/Library/Developer/CommandLineTools
/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
26.2
"triple": "arm64-apple-macosx15.0"
```

如果 `which -a swift` 出现第二个路径（Homebrew / swiftly / Xcode），或
`xcode-select -p` / `SDKROOT` 指向别的 SDK，就是那个环境自己的问题，不是项目代码。
切换回 CLT：

```sh
sudo xcode-select -s /Library/Developer/CommandLineTools
```

（有完整 Xcode 时也可以切到 Xcode，但本项目只需要 CLT。）

## 排错：ModuleCache 权限

如果看到：

```
unable to open ... /Users/<user>/.cache/clang/ModuleCache
```

优先加 `--disable-sandbox`。仍然需要缓存目录时，指定一个可写位置：

```sh
CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/clang-module-cache" \
  swift build -c release --disable-sandbox --arch arm64
```

并检查目录归属：

```sh
ls -ld ~/.cache ~/.cache/clang ~/.cache/clang/ModuleCache
```

如果是 root 留下的缓存，修正归属即可（不要删整个 `~/.cache`）：

```sh
sudo chown -R "$(id -u):$(id -g)" ~/.cache/clang
```

## 构建产物

- `dist/Battery Limiter.app`：ad-hoc 签名，仅本机使用；不发布预编译包。
- `.build/vendor-bclm/release/bclm_loop`：内嵌进 App 的 CLI。
- 源码快照：`vendor/bclm_loop`（上游 MIT），本项目代码为 GPL-3.0。
