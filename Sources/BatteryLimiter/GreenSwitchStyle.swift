// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

/// A switch that is green when on and grey when off, matching the look of
/// macOS System Settings rather than the system accent colour.
struct GreenSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        // No spacer between the label and the switch, so a caller that puts
        // its own label in front of the toggle gets them right next to each
        // other. Callers that want the switch at the trailing edge use a
        // Spacer in their own layout.
        HStack(spacing: 8) {
            configuration.label
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? Color.green : Color.gray.opacity(0.45))
                    .frame(width: 38, height: 22)
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    .frame(width: 18, height: 18)
                    .padding(.horizontal, 2)
            }
            .animation(.easeInOut(duration: 0.15), value: configuration.isOn)
            .contentShape(Rectangle())
            .onTapGesture { configuration.isOn.toggle() }
        }
        .buttonStyle(.plain)
        // Keep the standard switch for VoiceOver and keyboard control.
        .accessibilityRepresentation {
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}
