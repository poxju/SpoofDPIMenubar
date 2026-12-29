import SwiftUI

/// Unified semantic status color language shared across Notch, Menu Bar, and Window UIs.
enum SpoofLightState: Equatable {
    case error      // Soft red — cannot run SpoofDPI or proxy failed
    case idle       // Soft yellow — idle / disconnected
    case busy       // Warm amber — connecting / disconnecting
    case connected  // Soft green — connected & healthy

    @MainActor
    static func from(appState: AppState) -> SpoofLightState {
        if appState.isBusy { return .busy }
        if appState.lastError != nil { return .error }
        if let proxyTest = appState.diagnostics.proxyTest, !proxyTest.ok { return .error }
        if appState.isRunning { return .connected }
        return .idle
    }

    var coreColor: Color {
        switch self {
        case .error:     return Color(red: 1.0, green: 0.38, blue: 0.38)
        case .idle:      return Color(red: 1.0, green: 0.84, blue: 0.36)
        case .busy:      return Color(red: 1.0, green: 0.78, blue: 0.28)
        case .connected: return Color(red: 0.32, green: 0.92, blue: 0.54)
        }
    }

    var glowColor: Color {
        switch self {
        case .error:     return Color(red: 1.0, green: 0.22, blue: 0.26)
        case .idle:      return Color(red: 1.0, green: 0.72, blue: 0.18)
        case .busy:      return Color(red: 1.0, green: 0.65, blue: 0.14)
        case .connected: return Color(red: 0.18, green: 0.84, blue: 0.44)
        }
    }

    /// Deeper readable variant for light macOS surfaces (Window / Menu Bar in Light Mode).
    var surfaceTextColor: Color {
        switch self {
        case .error:     return Color(red: 0.88, green: 0.25, blue: 0.25)
        case .idle:      return Color(red: 0.76, green: 0.58, blue: 0.08)
        case .busy:      return Color(red: 0.84, green: 0.52, blue: 0.06)
        case .connected: return Color(red: 0.16, green: 0.68, blue: 0.36)
        }
    }
}

/// Springy press-scale style for tactile icon and pill buttons.
struct TactilePressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.94

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
    }
}

/// Crisp, tactile power toggle with hover glow, press bounce, and smooth rotating arc while busy.
struct TactilePowerButton: View {
    let state: SpoofLightState
    let isRunning: Bool
    let isBusy: Bool
    var size: CGFloat = 56
    var darkSurface: Bool = true
    let action: () -> Void

    @State private var isHovering = false
    @State private var spinAngle: Double = 0

    private var fillOpacity: Double {
        if darkSurface {
            switch state {
            case .connected: return isHovering ? 0.28 : 0.21
            case .error:     return isHovering ? 0.26 : 0.18
            case .busy:      return 0.18
            case .idle:      return isHovering ? 0.18 : 0.11
            }
        } else {
            switch state {
            case .connected: return isHovering ? 0.24 : 0.16
            case .error:     return isHovering ? 0.22 : 0.15
            case .busy:      return 0.16
            case .idle:      return isHovering ? 0.18 : 0.11
            }
        }
    }

    private var strokeOpacity: Double {
        if isBusy { return 0.22 }
        return isHovering ? 0.85 : 0.58
    }

    private var iconColor: Color {
        if darkSurface {
            return state == .idle ? Color.white.opacity(isHovering ? 1.0 : 0.92) : state.coreColor
        } else {
            return state == .idle ? Color.primary.opacity(isHovering ? 1.0 : 0.85) : state.surfaceTextColor
        }
    }

    var body: some View {
        let color = state.coreColor
        let shadowOpacity = isHovering ? 0.42 : (isRunning ? 0.28 : 0.12)

        Button {
            guard !isBusy else { return }
            action()
        } label: {
            ZStack {
                Circle()
                    .fill(color.opacity(fillOpacity))
                    .frame(width: size, height: size)
                    .shadow(color: state.glowColor.opacity(shadowOpacity), radius: isHovering ? 12 : 8)

                Circle()
                    .strokeBorder(color.opacity(strokeOpacity), lineWidth: 1.5)
                    .frame(width: size, height: size)

                if isBusy {
                    Circle()
                        .trim(from: 0.08, to: 0.72)
                        .stroke(
                            AngularGradient(
                                colors: [color.opacity(0.05), color],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                        )
                        .frame(width: size - 2, height: size - 2)
                        .rotationEffect(.degrees(spinAngle))
                }

                Image(systemName: "power")
                    .font(.system(size: size * 0.37, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .opacity(isBusy ? 0.65 : 1.0)
                    .scaleEffect(isHovering && !isBusy ? 1.06 : 1.0)
            }
            .contentShape(Circle())
            .scaleEffect(isHovering && !isBusy ? 1.04 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isHovering)
            .animation(.easeInOut(duration: 0.32), value: state)
        }
        .buttonStyle(TactilePressStyle(pressedScale: 0.91))
        .disabled(isBusy)
        .onHover { hovering in
            isHovering = hovering
        }
        .onAppear { syncSpin() }
        .onChange(of: isBusy) { _, _ in syncSpin() }
        .help(isBusy ? "Working…" : (isRunning ? "Disconnect SpoofDPI" : "Connect SpoofDPI"))
    }

    private func syncSpin() {
        if isBusy {
            spinAngle = 0
            withAnimation(.linear(duration: 0.95).repeatForever(autoreverses: false)) {
                spinAngle = 360
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                spinAngle = 0
            }
        }
    }
}

/// Copyable monospace proxy endpoint pill with instant Copied feedback.
struct EndpointBadge: View {
    var darkSurface: Bool = true
    @State private var copied = false
    @State private var hovering = false

    private var endpoint: String {
        "\(SpoofDPIProcess.address):\(SpoofDPIProcess.port)"
    }

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(endpoint, forType: .string)
            withAnimation(.snappy(duration: 0.2)) {
                copied = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.easeOut(duration: 0.22)) {
                    copied = false
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(copied ? "Copied!" : endpoint)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .contentTransition(.opacity)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(copied ? Color.green : (darkSurface ? .white.opacity(0.55) : .secondary))
            }
            .foregroundStyle(darkSurface ? Color.white.opacity(hovering ? 0.95 : 0.78) : Color.primary.opacity(hovering ? 1.0 : 0.8))
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule(style: .continuous)
                    .fill(
                        darkSurface
                            ? Color.white.opacity(hovering ? 0.14 : 0.08)
                            : Color.primary.opacity(hovering ? 0.10 : 0.06)
                    )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(TactilePressStyle(pressedScale: 0.96))
        .onHover { hovering = $0 }
        .help("Copy proxy address (\(endpoint))")
    }
}
