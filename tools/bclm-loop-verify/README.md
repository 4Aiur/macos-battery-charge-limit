# bclm-loop-verify

本机（只有 CommandLineTools、没有完整 Xcode）用于验证 vendored `bclm_loop`
中 `FirmwareLimitRegister.firstMetadataMismatch` 逻辑的小工具，不参与 App 构建。

- `main.swift`：16 项断言，验证 bfD0/bfF0/bfE0 元数据不匹配时返回正确寄存器，
  以及 `acceptsMetadata` 的回归行为。
- `XCTestShim.swift`：最小 XCTest 垫片，只用于对 `vendor/bclm_loop/Tests`
  做 `-typecheck`；不执行断言，真实测试仍由上游 CI 的完整 Xcode 运行。
- `run.sh`：编译并运行断言，再对 vendored 测试文件做类型检查：

```sh
bash tools/bclm-loop-verify/run.sh
```

源码路径固定指向 `vendor/bclm_loop`，所以整个 GUI 仓库仍然自包含。
