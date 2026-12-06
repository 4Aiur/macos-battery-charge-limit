// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import BatteryLimiterCore

struct PopoverView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingDischarge = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if let warning = model.staleWarning {
                banner(warning, color: .orange, systemImage: "exclamationmark.triangle.fill")
            }
            if let notice = model.systemChargeLimitNotice {
                banner(notice, color: .orange, systemImage: "info.circle.fill")
            }
            if let error = model.lastError {
                banner(error, color: .red, systemImage: "xmark.octagon.fill")
            }
            if let info = model.info {
                banner(info, color: .green, systemImage: "checkmark.circle.fill")
            }

            Divider()
            healthRow
            Divider()
            targetSection
            Divider()
            dischargeSection
            Divider()
            caffeineSection
            Divider()
            catSection
            Divider()
            engineSection
            Divider()
            languageSection
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 360)
        .onAppear { model.refresh() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: Formatting.batterySymbol(level: model.level))
                .font(.system(size: 26))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.level)%")
                    .font(.system(size: 22, weight: .semibold))
                    .monospacedDigit()
                Text(model.powerStateSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var healthRow: some View {
        if let summary = model.healthSummary {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "heart.text.square")
                        .foregroundStyle(model.healthNeedsAttention ? .orange : .secondary)
                    Text(summary)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(model.healthNeedsAttention ? .orange : .secondary)
                    Spacer(minLength: 0)
                }
                .help(L10n.t("health.help"))

                if let power = model.powerSummary {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt")
                            .foregroundStyle(.secondary)
                        Text(power)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                    .help(L10n.t("power.help"))
                }
            }
        }
    }

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.t("target.title")).font(.headline)
                Spacer()
                Text("\(model.pendingTarget)%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: Binding(
                    get: { Double(model.pendingTarget) },
                    set: { model.setPendingTarget(Int($0.rounded())) }
                ),
                in: 40...80,
                step: 1
            )

            Text(model.bandSummary)
                .font(.caption2)
                .foregroundStyle(.secondary)

            Button {
                Task { await model.applyTarget() }
            } label: {
                Text(model.engine.persistent ? L10n.t("target.apply") : L10n.t("target.enable"))
                    .frame(maxWidth: .infinity)
            }
            .disabled(!model.canApply)

            if model.binaryPath == nil {
                Text(L10n.t("target.missingBinary"))
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
    }

    private var dischargeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t("discharge.title")).font(.headline)
                if let status = model.dischargeInlineStatus {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(model.dischargeInlineStatusColor)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { model.isDischarging || model.dischargeIntent },
                        set: { newValue in
                            if newValue {
                                confirmingDischarge = true
                            } else {
                                confirmingDischarge = false
                                model.setDischarge(false)
                            }
                        }
                    )
                )
                .labelsHidden()
                .toggleStyle(GreenSwitchStyle())
                .disabled(
                    model.busy
                        || (!model.isDischarging
                            && (model.dischargeGate != .ok || confirmingDischarge))
                )
            }

            // MenuBarExtra 面板会被系统弹窗挤掉，确认必须内联在面板里。
            if confirmingDischarge {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("discharge.confirmBody", model.target))
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        Button(L10n.t("discharge.cancel")) {
                            confirmingDischarge = false
                        }
                        Button(L10n.t("discharge.confirm")) {
                            confirmingDischarge = false
                            model.setDischarge(true)
                        }
                    }
                    .controlSize(.small)
                }
                .padding(8)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            }

            Text(L10n.t("discharge.autoStop", model.target))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .help(L10n.t("discharge.help"))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var caffeineSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t("caffeine.title")).font(.headline)
                Text(model.caffeineMode.localizedDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if let remaining = model.caffeineRemainingText {
                    Text(remaining)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Toggle("", isOn: Binding(get: { model.caffeineOn }, set: { model.setCaffeine($0) }))
                    .labelsHidden()
                    .toggleStyle(GreenSwitchStyle())
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(L10n.t("caffeine.mode"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .leading)
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.caffeineMode },
                            set: { model.updateCaffeineSettings(mode: $0) }
                        )
                    ) {
                        ForEach(CaffeineMode.allCases, id: \.self) { mode in
                            Text(mode.localizedLabel).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    // A new identity makes SwiftUI build a fresh AppKit
                    // control, otherwise the menu keeps the old language.
                    .id(model.language)
                    .layoutPriority(1)
                    .frame(minWidth: 104)

                    Text(L10n.t("caffeine.duration"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    Picker(
                        "",
                        selection: Binding(
                            get: { model.caffeineDuration },
                            set: { model.updateCaffeineSettings(duration: $0) }
                        )
                    ) {
                        ForEach(CaffeineDuration.presets, id: \.self) { duration in
                            Text(duration.localizedLabel).tag(duration)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .id(model.language)
                    .frame(width: 92)
                }

                Divider()

                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.t("sleep.title")).font(.headline)
                    Text(L10n.t("sleep.hint"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.stopChargingBeforeSleep },
                            set: { model.setStopChargingBeforeSleep($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(GreenSwitchStyle())
                }
            }
        }
    }

    private var catSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L10n.t("icon.title")).font(.headline)
                Spacer()
                Picker(
                    "",
                    selection: Binding(
                        get: { model.catAnimationMode },
                        set: { model.setCatAnimationMode($0) }
                    )
                ) {
                    ForEach(CatAnimationMode.allCases, id: \.self) { mode in
                        Text(mode.localizedLabel).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .id(model.language)
                .frame(maxWidth: 210)
            }

            Text(model.catAnimationHint)
                .font(.caption2)
                .foregroundStyle(model.catAnimationRunning ? .orange : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var engineSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t("engine.title")).font(.headline)
                Text(model.engineSummary)
                    .font(.caption)
                    .foregroundStyle(model.engine.isRunning ? .green : .secondary)
                Spacer(minLength: 8)
                Text(model.engine.persistent ? L10n.t("engine.launchDaemon") : L10n.t("engine.notLoaded"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button(model.engine.persistent ? L10n.t("engine.reinstall") : L10n.t("engine.enable")) {
                    Task { await model.applyTarget() }
                }
                .disabled(model.busy || model.binaryPath == nil)

                Button(L10n.t("engine.disable")) {
                    Task { await model.disableEngine() }
                }
                .disabled(model.busy || (!model.engine.persistent && !model.engine.plistExists))

                if model.binaryPath == nil && model.engine.plistExists {
                    Button(L10n.t("engine.forceRemove")) {
                        Task { await model.disableEngine() }
                    }
                    .disabled(model.busy)
                }

                Spacer(minLength: 12)

                Text(L10n.t("login.title"))
                    .font(.headline)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { model.loginItemEnabled },
                        set: { model.setLoginItem($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(GreenSwitchStyle())
            }
            .controlSize(.small)

            if model.loginItemStale {
                Text(L10n.t("login.stale"))
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if model.installedBinaryMismatch {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(L10n.t("engine.oldPath"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(L10n.t("engine.repair")) {
                        Task { await model.applyTarget() }
                    }
                    .controlSize(.small)
                    .disabled(model.busy)
                }
            }

            if model.staleWarning != nil {
                Button(L10n.t("engine.reinstall")) {
                    Task { await model.applyTarget() }
                }
                .controlSize(.small)
                .disabled(model.busy || model.binaryPath == nil)
            }
        }
    }

    private var languageSection: some View {
        HStack {
            Text(L10n.t("language.title"))
                .font(.headline)
            Spacer()
            Picker(
                "",
                selection: Binding(
                    get: { model.language },
                    set: { model.setLanguage($0) }
                )
            ) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .id(model.language)
            .frame(maxWidth: 150)
        }
        .controlSize(.small)
    }

    private var footer: some View {
        HStack {
            Text("Battery Limiter")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Button(L10n.t("footer.quit")) { model.prepareForQuit() }
                .controlSize(.small)
        }
    }

    private func banner(_ text: String, color: Color, systemImage: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }
}
