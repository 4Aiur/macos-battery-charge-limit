// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

// 不依赖 XCTest 的独立校验（CI 需要完整 Xcode，本机只有 CommandLineTools）。
// 验证 FirmwareLimitRegister.firstMetadataMismatch 的行为。

var failures = 0
func check(_ condition: Bool, _ message: String) {
    if condition {
        print("  ✓ \(message)")
    } else {
        print("  ✗ \(message)")
        failures += 1
    }
}

print("== firstMetadataMismatch ==")

// 全部元数据匹配 → nil
check(FirmwareLimitRegister.firstMetadataMismatch { _ in nil } == nil,
      "全部缺失 → nil")
check(FirmwareLimitRegister.firstMetadataMismatch { $0.key.info } == nil,
      "全部匹配 → nil")
check(FirmwareLimitRegister.firstMetadataMismatch { _ in DataType(type: 0, size: 0) } == nil,
      "空元数据 → nil")

// 单个不匹配 → 返回该寄存器
let hexD0 = DataType(type: FourCharCode(fromString: "hex_"), size: 2)
check(FirmwareLimitRegister.firstMetadataMismatch({ register in
    register == .upper ? hexD0 : register.key.info
}) == .upper,
      "bfD0 为 hex_/2 → 报 .upper")

check(FirmwareLimitRegister.firstMetadataMismatch({ register in
    register == .activation ? DataType(type: FourCharCode(fromString: "hex_"), size: 2) : register.key.info
}) == .activation,
      "bfF0 不匹配 → 报 .activation")

check(FirmwareLimitRegister.firstMetadataMismatch({ register in
    register == .lower ? DataType(type: FourCharCode(fromString: "hex_"), size: 2) : register.key.info
}) == .lower,
      "bfE0 不匹配 → 报 .lower")

// 多个不匹配 → 返回第一个
check(FirmwareLimitRegister.firstMetadataMismatch({ register in
    register == .upper || register == .lower ? hexD0 : register.key.info
}) == .upper,
      "多个不匹配 → 返回第一个 (.upper)")

print("== 回归：acceptsMetadata 语义未变 ==")
for register in FirmwareLimitRegister.allCases {
    check(register.acceptsMetadata(DataType(type: 0, size: 0)),
          "\(register.rawValue) 接受空元数据")
    check(register.acceptsMetadata(register.key.info),
          "\(register.rawValue) 接受自身元数据")
    check(!register.acceptsMetadata(hexD0),
          "\(register.rawValue) 拒绝 hex_/2")
}

print("== ShouldPreventSleep ==")

check(ShouldPreventSleep(isACPower: true, isDischarging: false, needLimit: false),
      "插电且允许充电 → 阻止休眠")
check(!ShouldPreventSleep(isACPower: true, isDischarging: false, needLimit: true),
      "插电且已到上限 → 放行")
check(!ShouldPreventSleep(isACPower: false, isDischarging: false, needLimit: false),
      "电池供电 → 放行")
check(!ShouldPreventSleep(isACPower: false, isDischarging: false, needLimit: true),
      "电池供电且已到上限 → 放行")
check(!ShouldPreventSleep(isACPower: nil, isDischarging: false, needLimit: false),
      "电源状态未知 → 放行")
check(!ShouldPreventSleep(isACPower: nil, isDischarging: false, needLimit: true),
      "电源状态未知且已到上限 → 放行")
check(ShouldPreventSleep(isACPower: false, isDischarging: true, needLimit: false),
      "强制放电中（系统报电池）→ 阻止休眠")
check(!ShouldPreventSleep(isACPower: false, isDischarging: true, needLimit: true),
      "强制放电中且已到上限 → 放行")

print(failures == 0 ? "\n全部通过" : "\n失败 \(failures) 项")
exit(failures == 0 ? 0 : 1)
