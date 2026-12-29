import AppKit
import SwiftUI

private enum WindowSection: String, CaseIterable, Identifiable {
    case overview
    case network
    case general
    case updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .network: return "Proxy & Tools"
        case .general: return "General"
        case .updates: return "Updates"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: return "bolt.shield"
        case .network: return "network"
        case .general: return "slider.horizontal.3"
        case .updates: return "arrow.triangle.2.circlepath"
        }
    }
}

struct MainWindowView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var settings = SettingsStore.shared

    @Namespace private var sidebarNS

    @State private var selection: WindowSection = .overview
    @State private var hoveredSection: WindowSection?
    @State private var hoveredModeCard: AppUIMode?
    @State private var dnsMessage: String?
    @State private var quicMessage: String?
    @State private var isWorking = false

    private var lightState: SpoofLightState {
        SpoofLightState.from(appState: appState)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 208)
                .background(.ultraThinMaterial)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sectionHeader

                    ZStack(alignment: .topLeading) {
                        switch selection {
                        case .overview:
                            overviewSection
                                .transition(.opacity.combined(with: .offset(y: 4)))
                        case .network:
                            networkSection
                                .transition(.opacity.combined(with: .offset(y: 4)))
                        case .general:
                            generalSection
                                .transition(.opacity.combined(with: .offset(y: 4)))
                        case .updates:
                            updatesSection
                                .transition(.opacity.combined(with: .offset(y: 4)))
                        }
                    }
                    .animation(.spring(response: 0.28, dampingFraction: 0.84), value: selection)
                }
                .padding(.horizontal, 24)
                .padding(.top, 36)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .ignoresSafeArea(.container, edges: .top)
        .animation(.easeInOut(duration: 0.35), value: lightState)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Brand header (clears native traffic light buttons)
            HStack(spacing: 10) {
                Image("MenuBarIcon")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .foregroundStyle(lightState.coreColor)
                    .padding(7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(lightState.coreColor.opacity(0.14))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("SpoofDPI")
                        .font(.headline.weight(.bold))
                    HStack(spacing: 5) {
                        Circle()
                            .fill(lightState.coreColor)
                            .frame(width: 7, height: 7)
                            .shadow(color: lightState.glowColor.opacity(0.6), radius: 3)
                        Text(appState.statusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .contentTransition(.opacity)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 38)

            // Navigation list with smooth sliding indicator
            VStack(spacing: 3) {
                ForEach(WindowSection.allCases) { section in
                    let isSelected = selection == section
                    let isHovered = hoveredSection == section

                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                            selection = section
                        }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: section.systemImage)
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 18)
                                .foregroundStyle(isSelected ? Color.accentColor : (isHovered ? Color.primary : Color.secondary))

                            Text(section.title)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? Color.primary : (isHovered ? Color.primary.opacity(0.85) : Color.secondary))

                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.14))
                                    .matchedGeometryEffect(id: "windowSidebarSelection", in: sidebarNS)
                            } else if isHovered {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(TactilePressStyle(pressedScale: 0.98))
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.14)) {
                            hoveredSection = hovering ? section : (hoveredSection == section ? nil : hoveredSection)
                        }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Quick UI Mode switcher + Quit
            VStack(alignment: .leading, spacing: 10) {
                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Interface")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .textCase(.uppercase)

                    ModeSwitcherBar(darkSurface: false, showLabels: false)
                }
                .padding(.horizontal, 14)

                HStack {
                    Text("v\(shortVersion)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Button("Quit", role: .destructive) {
                        appState.quitApp()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
        }
    }

    private var sectionHeader: some View {
        HStack {
            Text(selection.title)
                .font(.title2.weight(.bold))
                .contentTransition(.opacity)
            Spacer()
        }
    }

    // MARK: - Overview Section

    private var overviewSection: some View {
        let heroBorderColor: Color = lightState == .idle
            ? Color.primary.opacity(0.09)
            : lightState.coreColor.opacity(0.42)

        return VStack(alignment: .leading, spacing: 16) {
            // Hero connection card
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(lightState.coreColor)
                            .frame(width: 10, height: 10)
                            .shadow(color: lightState.glowColor.opacity(0.65), radius: 5)

                        Text(appState.statusText)
                            .font(.title3.weight(.bold))
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.2), value: appState.statusText)
                    }

                    Text(appState.diagnostics.phaseMessage ?? appState.detailText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.2), value: appState.diagnostics.phaseMessage ?? appState.detailText)

                    HStack(spacing: 8) {
                        EndpointBadge(darkSurface: false)

                        if settings.macSystemProxy {
                            Text("System Proxy")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 2)
                }

                Spacer()

                VStack(spacing: 6) {
                    TactilePowerButton(
                        state: lightState,
                        isRunning: appState.isRunning,
                        isBusy: appState.isBusy,
                        size: 60,
                        darkSurface: false
                    ) {
                        appState.toggle()
                    }

                    Text(appState.isBusy ? "Working…" : (appState.isRunning ? "Disconnect" : "Connect"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(appState.isRunning ? lightState.surfaceTextColor : .secondary)
                        .contentTransition(.opacity)
                }
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.quaternary.opacity(0.32))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(heroBorderColor, lineWidth: 1)
                    )
            )

            // Diagnostics 2x2 Grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                diagnosticCard(
                    title: "Proxy Health",
                    value: proxyCardValue,
                    icon: "antenna.radiowaves.left.and.right",
                    tint: proxyCardTint
                )
                diagnosticCard(
                    title: "System Proxy",
                    value: systemProxyCardValue,
                    icon: "globe",
                    tint: systemProxyCardTint
                )
                diagnosticCard(
                    title: "Safari Routing",
                    value: safariCardValue,
                    icon: "safari",
                    tint: safariCardTint
                )
                diagnosticCard(
                    title: "QUIC Block",
                    value: quicCardValue,
                    icon: "lock.shield",
                    tint: quicCardTint
                )
            }

            if appState.diagnostics.needsSafariSetup {
                SetupBannerView()
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: appState.diagnostics.needsSafariSetup)
    }

    private func diagnosticCard(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .contentTransition(.opacity)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    // MARK: - Proxy & Tools Section

    private var networkSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            card {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Automatic System Proxy")
                            .font(.subheadline.weight(.semibold))
                        Text("Routes Safari and other macOS apps through SpoofDPI and serves a local PAC file on \(PACServer.pacURL.absoluteString).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.macSystemProxy)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }

            card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Network Tools")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Flush DNS Cache")
                                .font(.subheadline.weight(.medium))
                            Text(dnsMessage ?? "Clears cached DNS entries if pages fail to resolve.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Flush DNS") {
                            Task {
                                isWorking = true
                                dnsMessage = await appState.flushDNS()
                                isWorking = false
                            }
                        }
                        .controlSize(.small)
                        .disabled(isWorking)
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Remove QUIC Block")
                                .font(.subheadline.weight(.medium))
                            Text(quicMessage ?? "Removes the pf firewall rule blocking UDP/443.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", role: .destructive) {
                            Task {
                                isWorking = true
                                do {
                                    try await appState.removeQuicBlock()
                                    quicMessage = "Removed"
                                } catch {
                                    quicMessage = error.localizedDescription
                                }
                                isWorking = false
                            }
                        }
                        .controlSize(.small)
                        .disabled(isWorking || !settings.quicBlockInstalled)
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("macOS Network Settings")
                                .font(.subheadline.weight(.medium))
                            Text("Inspect system proxy configuration directly in System Settings.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Open Settings") {
                            appState.openNetworkSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    // MARK: - General Section

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Interface Mode")
                    .font(.subheadline.weight(.semibold))

                HStack(spacing: 10) {
                    ForEach(AppUIMode.allCases) { mode in
                        uiModeCard(mode)
                    }
                }
            }

            card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Open notch on hover")
                                .font(.subheadline.weight(.medium))
                            Text("Expand the notch automatically when hovering near the top center.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.notchOpenOnHover)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Start at login")
                                .font(.subheadline.weight(.medium))
                            Text("Launch SpoofDPI automatically when you sign in.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.startAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .onChange(of: settings.startAtLogin) { _, enabled in
                                LoginItemManager.setEnabled(enabled)
                            }
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show Dock icon in Menu Bar / Notch mode")
                                .font(.subheadline.weight(.medium))
                            Text("Window mode always displays a Dock icon.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.showDockIcon)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }
        }
    }

    private func uiModeCard(_ mode: AppUIMode) -> some View {
        let isSelected = settings.uiMode == mode
        let isHovered = hoveredModeCard == mode

        return Button {
            PresentationManager.shared.switchMode(to: mode)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                modePreviewIllustration(mode, selected: isSelected)
                    .frame(height: 54)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )

                HStack(spacing: 5) {
                    Image(systemName: mode.systemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    Text(mode.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }

                Text(mode.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(isHovered ? 0.05 : 0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.18 : 0.08),
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .scaleEffect(isHovered && !isSelected ? 1.015 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isHovered)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(TactilePressStyle(pressedScale: 0.97))
        .onHover { hovering in
            hoveredModeCard = hovering ? mode : (hoveredModeCard == mode ? nil : hoveredModeCard)
        }
    }

    @ViewBuilder
    private func modePreviewIllustration(_ mode: AppUIMode, selected: Bool) -> some View {
        let accent = selected ? Color.accentColor : Color.secondary
        switch mode {
        case .window:
            VStack(spacing: 0) {
                HStack(spacing: 3) {
                    Circle().fill(Color.red.opacity(0.7)).frame(width: 4, height: 4)
                    Circle().fill(Color.orange.opacity(0.7)).frame(width: 4, height: 4)
                    Circle().fill(Color.green.opacity(0.7)).frame(width: 4, height: 4)
                    Spacer()
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 4)
                Divider()
                HStack(spacing: 0) {
                    Rectangle().fill(accent.opacity(0.18)).frame(width: 22)
                    Spacer()
                    Circle().fill(SpoofLightState.connected.coreColor).frame(width: 10, height: 10)
                        .padding(.trailing, 10)
                }
            }
            .frame(width: 76, height: 40)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(accent.opacity(0.45), lineWidth: 1))

        case .menuBar:
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Circle().fill(accent).frame(width: 4, height: 4)
                        .padding(.trailing, 14)
                }
                .frame(height: 10)
                .background(Color.primary.opacity(0.12))

                HStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(accent.opacity(0.5), lineWidth: 1))
                        .frame(width: 28, height: 28)
                        .padding(.trailing, 6)
                        .padding(.top, 3)
                }
                Spacer(minLength: 0)
            }
            .frame(width: 76, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))

        case .notch:
            VStack(spacing: 0) {
                ZStack {
                    HStack(spacing: 34) {
                        Ellipse().fill(SpoofLightState.connected.glowColor.opacity(0.55)).frame(width: 5, height: 8).blur(radius: 2)
                        Ellipse().fill(SpoofLightState.connected.glowColor.opacity(0.55)).frame(width: 5, height: 8).blur(radius: 2)
                    }

                    NotchShape(topCornerRadius: 4, bottomCornerRadius: 6)
                        .fill(Color.black)
                        .overlay {
                            HStack {
                                Capsule()
                                    .fill(SpoofLightState.connected.coreColor)
                                    .frame(width: 1.5, height: 7)
                                    .padding(.leading, 5)
                                Spacer()
                                Capsule()
                                    .fill(SpoofLightState.connected.coreColor)
                                    .frame(width: 1.5, height: 7)
                                    .padding(.trailing, 5)
                            }
                        }
                        .frame(width: 44, height: 12)
                }
                Spacer()
            }
            .frame(width: 76, height: 40)
            .background(
                LinearGradient(
                    colors: [accent.opacity(0.18), accent.opacity(0.05)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(accent.opacity(0.45), lineWidth: 1))
        }
    }

    // MARK: - Updates Section

    private var updatesSection: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automatic Update Checks")
                            .font(.subheadline.weight(.medium))
                        Text("Check GitHub Releases via Sparkle.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $settings.updateFrequency) {
                        ForEach(UpdateFrequency.allCases) { frequency in
                            Text(frequency.title).tag(frequency)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current Version")
                            .font(.subheadline.weight(.medium))
                        Text(fullVersion)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check for Updates") {
                        UpdateController.shared.checkForUpdates()
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Helpers

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    private var proxyCardValue: String {
        if let test = appState.diagnostics.proxyTest {
            return test.ok ? "Verified (\(test.httpCode))" : test.message
        }
        return appState.isRunning ? "Listening on :\(SpoofDPIProcess.port)" : "Idle"
    }

    private var proxyCardTint: Color {
        if let test = appState.diagnostics.proxyTest {
            return test.ok ? SpoofLightState.connected.surfaceTextColor : SpoofLightState.error.surfaceTextColor
        }
        if appState.lastError != nil { return SpoofLightState.error.surfaceTextColor }
        return appState.isRunning ? SpoofLightState.connected.surfaceTextColor : SpoofLightState.idle.surfaceTextColor
    }

    private var systemProxyCardValue: String {
        if !settings.macSystemProxy { return "Disabled (manual)" }
        if let ok = appState.diagnostics.systemProxyOk {
            return ok ? "Configured & Active" : "Needs attention"
        }
        return appState.isRunning ? "Active" : "Ready on connect"
    }

    private var systemProxyCardTint: Color {
        if !settings.macSystemProxy { return .secondary }
        if let ok = appState.diagnostics.systemProxyOk {
            return ok ? SpoofLightState.connected.surfaceTextColor : SpoofLightState.idle.surfaceTextColor
        }
        return appState.isRunning ? SpoofLightState.connected.surfaceTextColor : .secondary
    }

    private var safariCardValue: String {
        if let using = appState.diagnostics.safariUsingProxy {
            return using ? "Using proxy" : "Bypassing proxy"
        }
        return "Standby"
    }

    private var safariCardTint: Color {
        if let using = appState.diagnostics.safariUsingProxy {
            return using ? SpoofLightState.connected.surfaceTextColor : SpoofLightState.idle.surfaceTextColor
        }
        return .secondary
    }

    private var quicCardValue: String {
        if let blocked = appState.diagnostics.quicBlocked {
            return blocked ? "UDP/443 Blocked" : "Not blocked"
        }
        return settings.quicBlockInstalled ? "Installed" : "Not installed"
    }

    private var quicCardTint: Color {
        if let blocked = appState.diagnostics.quicBlocked {
            return blocked ? SpoofLightState.connected.surfaceTextColor : SpoofLightState.idle.surfaceTextColor
        }
        return settings.quicBlockInstalled ? SpoofLightState.connected.surfaceTextColor : .secondary
    }

    private var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var fullVersion: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(shortVersion) (\(build))"
    }
}
