import SwiftUI

/// Smoothly animated 3-mode switcher (Window · Menu Bar · Notch) with sliding selection pill.
struct ModeSwitcherBar: View {
    @ObservedObject private var settings = SettingsStore.shared
    var darkSurface: Bool = false
    var showLabels: Bool = false

    @Namespace private var namespace
    @State private var hoveredMode: AppUIMode?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppUIMode.allCases) { mode in
                let isSelected = settings.uiMode == mode
                let isHovered = hoveredMode == mode

                Button {
                    guard settings.uiMode != mode else { return }
                    PresentationManager.shared.switchMode(to: mode)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                        if showLabels {
                            Text(mode.title)
                                .font(.caption2.weight(isSelected ? .semibold : .medium))
                        }
                    }
                    .foregroundStyle(foregroundColor(selected: isSelected, hovered: isHovered))
                    .padding(.horizontal, showLabels ? 7 : 6.5)
                    .padding(.vertical, 4)
                    .background {
                        if isSelected {
                            Capsule(style: .continuous)
                                .fill(darkSurface ? Color.white.opacity(0.20) : Color.primary.opacity(0.12))
                                .matchedGeometryEffect(id: "activeModePill", in: namespace)
                        } else if isHovered {
                            Capsule(style: .continuous)
                                .fill(darkSurface ? Color.white.opacity(0.08) : Color.primary.opacity(0.06))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(TactilePressStyle(pressedScale: 0.94))
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        hoveredMode = hovering ? mode : (hoveredMode == mode ? nil : hoveredMode)
                    }
                }
                .help("Switch to \(mode.title) UI")
            }
        }
        .padding(2)
        .background(
            Capsule(style: .continuous)
                .fill(darkSurface ? Color.white.opacity(0.07) : Color.primary.opacity(0.05))
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: settings.uiMode)
    }

    private func foregroundColor(selected: Bool, hovered: Bool) -> Color {
        if darkSurface {
            if selected { return .white }
            return hovered ? .white.opacity(0.85) : .white.opacity(0.55)
        }
        if selected { return .primary }
        return hovered ? .primary.opacity(0.85) : .secondary
    }
}
