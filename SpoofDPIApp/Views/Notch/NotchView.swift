import AppKit
import SwiftUI

private enum NotchSettingsTab: String, CaseIterable, Identifiable {
    case proxy
    case general
    case updates
    case tools

    var id: String { rawValue }

    var title: String {
        switch self {
        case .proxy: return "Proxy"
        case .general: return "General"
        case .updates: return "Updates"
        case .tools: return "Tools"
        }
    }
}

struct NotchView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var model: NotchModel
    @ObservedObject private var settings = SettingsStore.shared

    let onToggleExpand: () -> Void
    let onCollapse: () -> Void
    let onHoverChange: (Bool) -> Void
    let onSelectTab: (NotchTab) -> Void

    @Namespace private var headerTabNS
    @Namespace private var settingsTabNS

    @State private var settingsTab: NotchSettingsTab = .proxy
    @State private var dnsMessage: String?
    @State private var quicMessage: String?
    @State private var isWorking = false
    @State private var pulseActive = false
    @State private var hoveredHeaderButton: String?
    @State private var hoveredAction: String?

    private var currentSize: CGSize {
        model.activeVisualSize(needsSafariSetup: appState.diagnostics.needsSafariSetup)
    }

    private var topRadius: CGFloat {
        model.isExpanded ? NotchGeometry.expandedTopRadius : NotchGeometry.collapsedTopRadius
    }

    private var bottomRadius: CGFloat {
        model.isExpanded ? NotchGeometry.expandedBottomRadius : NotchGeometry.collapsedBottomRadius
    }

    private var shape: NotchShape {
        NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius)
    }

    private var lightState: SpoofLightState {
        SpoofLightState.from(appState: appState)
    }

    private var ambientHaloOpacity: Double {
        if model.isExpanded { return 0.0 }
        if lightState == .busy {
            return pulseActive ? 0.68 : 0.22
        }
        return model.isHovering ? 0.68 : 0.46
    }

    private var filamentOpacity: Double {
        if lightState == .busy {
            return pulseActive ? 1.0 : 0.35
        }
        return model.isHovering ? 1.0 : 0.90
    }

    var body: some View {
        let notchH = model.geometry.hardwareNotchHeight
        let sideGlowOffsetX = (currentSize.width - topRadius * 2) / 2

        ZStack(alignment: .top) {
            // Soft ambient light spilling gently to the left and right sides of the notch (never below)
            ZStack {
                sideAmbientHalo(height: notchH)
                    .offset(x: -sideGlowOffsetX)

                sideAmbientHalo(height: notchH)
                    .offset(x: sideGlowOffsetX)
            }
            .frame(height: notchH)
            .opacity(model.isExpanded ? 0 : 1)
            .animation(.easeOut(duration: 0.18), value: model.isExpanded)
            .allowsHitTesting(false)

            ZStack(alignment: .top) {
                shape
                    .fill(Color.black)
                    .shadow(
                        color: Color.black.opacity(model.isExpanded ? 0.56 : 0.0),
                        radius: model.isExpanded ? 22 : 0,
                        y: model.isExpanded ? 11 : 0
                    )

                notchBody
                    .frame(width: currentSize.width, height: currentSize.height, alignment: .top)
                    .clipShape(shape)

                shape
                    .stroke(
                        LinearGradient(
                            colors: [Color.clear, Color.white.opacity(model.isExpanded ? 0.13 : 0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            }
            .frame(width: currentSize.width, height: currentSize.height, alignment: .top)
            .contentShape(shape)
            .onHover(perform: onHoverChange)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.42), value: lightState)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: appState.diagnostics.needsSafariSetup)
        .onAppear { updatePulseAnimation() }
        .onChange(of: appState.isBusy) { _, _ in updatePulseAnimation() }
    }

    private func sideAmbientHalo(height: CGFloat) -> some View {
        Ellipse()
            .fill(lightState.glowColor.opacity(ambientHaloOpacity))
            .frame(width: 14, height: max(12, height * 0.46))
            .blur(radius: 6)
    }

    private func updatePulseAnimation() {
        if appState.isBusy {
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                pulseActive = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                pulseActive = false
            }
        }
    }

    // MARK: - Masked Smooth Morph Body (Zero Reflow)

    private var notchBody: some View {
        ZStack(alignment: .top) {
            // Collapsed side-light strip smoothly fades away as the notch opens.
            collapsedContent
                .padding(.horizontal, NotchGeometry.collapsedTopRadius)
                .opacity(model.isExpanded ? 0 : 1)
                .blur(radius: model.isExpanded ? 4 : 0)
                .animation(.easeOut(duration: 0.14), value: model.isExpanded)
                .contentShape(Rectangle())
                .onTapGesture {
                    onToggleExpand()
                }
                .allowsHitTesting(!model.isExpanded)

            // Expanded Dynamic Island UI stays locked to its target width so text/buttons never reflow mid-spring.
            expandedContent
                .frame(width: model.geometry.expandedBodyWidth, alignment: .top)
                .opacity(model.isExpanded ? 1 : 0)
                .scaleEffect(model.isExpanded ? 1.0 : 0.94, anchor: .top)
                .blur(radius: model.isExpanded ? 0 : 6)
                .animation(
                    model.isExpanded
                        ? .spring(response: 0.34, dampingFraction: 0.84).delay(0.05)
                        : .easeOut(duration: 0.12),
                    value: model.isExpanded
                )
                .allowsHitTesting(model.isExpanded)
        }
    }

    // MARK: - Collapsed Left & Right Soft Lights

    private var collapsedContent: some View {
        let notchH = model.geometry.hardwareNotchHeight

        return HStack(spacing: 0) {
            sideLightStrip(notchHeight: notchH, alignment: .leading)
                .frame(width: NotchGeometry.collapsedSideWidth, height: notchH)

            ZStack {
                if !model.geometry.hasPhysicalNotch {
                    Text("SpoofDPI")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(model.isHovering ? 0.88 : 0.56))
                }
            }
            .frame(width: model.geometry.hardwareNotchWidth, height: notchH)

            sideLightStrip(notchHeight: notchH, alignment: .trailing)
                .frame(width: NotchGeometry.collapsedSideWidth, height: notchH)
        }
    }

    private func sideLightStrip(notchHeight: CGFloat, alignment: HorizontalAlignment) -> some View {
        let core = lightState.coreColor
        let stripHeight = max(14, notchHeight * 0.54)
        let isLeading = alignment == .leading

        return ZStack(alignment: isLeading ? .leading : .trailing) {
            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.clear, core.opacity(0.45), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 6, height: stripHeight * 1.15)
                .blur(radius: 3)
                .opacity(filamentOpacity)

            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            .clear,
                            core.opacity(0.75),
                            core,
                            core.opacity(0.75),
                            .clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 2.5, height: stripHeight)
                .blur(radius: 0.6)
                .opacity(filamentOpacity)
                .padding(isLeading ? .leading : .trailing, 2.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isLeading ? .leading : .trailing)
    }

    // MARK: - Expanded Content

    private var expandedContent: some View {
        VStack(spacing: 0) {
            expandedHeaderBar
                .frame(height: model.geometry.hardwareNotchHeight)

            ZStack(alignment: .top) {
                if model.activeTab == .status {
                    expandedStatusBody
                        .transition(.opacity.combined(with: .offset(y: 4)))
                } else {
                    expandedSettingsBody
                        .transition(.opacity.combined(with: .offset(y: 4)))
                }
            }
            .animation(.spring(response: 0.30, dampingFraction: 0.84), value: model.activeTab)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)

            Spacer(minLength: 0)

            expandedFooter
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .frame(height: model.expandedHeight(needsSafariSetup: appState.diagnostics.needsSafariSetup), alignment: .top)
    }

    /// Top bar splits cleanly to the left and right of the MacBook camera cutout.
    private var expandedHeaderBar: some View {
        let sideWidth = model.geometry.expandedSideWingWidth
        return HStack(spacing: 0) {
            // Left of camera: Brand + live soft status dot
            HStack(spacing: 6) {
                Image("MenuBarIcon")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
                    .foregroundStyle(lightState.coreColor)

                Text("SpoofDPI")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.leading, 14)
            .frame(width: sideWidth, alignment: .leading)

            // Center: Physical camera safe zone (click to collapse)
            Color.clear
                .frame(width: model.geometry.hardwareNotchWidth)
                .contentShape(Rectangle())
                .onTapGesture {
                    onCollapse()
                }

            // Right of camera: Smooth sliding tab pill + collapse button
            HStack(spacing: 5) {
                HStack(spacing: 2) {
                    headerTabButton(tab: .status, systemName: "bolt.shield", help: "Status")
                    headerTabButton(tab: .settings, systemName: "gearshape", help: "Settings")
                }
                .padding(2)
                .background(Color.white.opacity(0.07), in: Capsule(style: .continuous))

                Button(action: onCollapse) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(hoveredHeaderButton == "collapse" ? .white : .white.opacity(0.55))
                        .frame(width: 24, height: 22)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(hoveredHeaderButton == "collapse" ? 0.16 : 0.07))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(TactilePressStyle(pressedScale: 0.90))
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        hoveredHeaderButton = hovering ? "collapse" : (hoveredHeaderButton == "collapse" ? nil : hoveredHeaderButton)
                    }
                }
                .help("Collapse Notch (Esc)")
            }
            .padding(.trailing, 12)
            .frame(width: sideWidth, alignment: .trailing)
        }
    }

    private func headerTabButton(tab: NotchTab, systemName: String, help: String) -> some View {
        let selected = model.activeTab == tab
        let hovered = hoveredHeaderButton == tab.id

        return Button {
            onSelectTab(tab)
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? .white : (hovered ? .white.opacity(0.85) : .white.opacity(0.52)))
                .frame(width: 24, height: 20)
                .background {
                    if selected {
                        Capsule(style: .continuous)
                            .fill(Color.white.opacity(0.20))
                            .matchedGeometryEffect(id: "notchHeaderTab", in: headerTabNS)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(TactilePressStyle(pressedScale: 0.92))
        .onHover { isOver in
            withAnimation(.easeOut(duration: 0.14)) {
                hoveredHeaderButton = isOver ? tab.id : (hoveredHeaderButton == tab.id ? nil : hoveredHeaderButton)
            }
        }
        .help(help)
    }

    // MARK: - Expanded Status Tab

    private var expandedStatusBody: some View {
        let cardBorderColor: Color = lightState == .idle
            ? Color.white.opacity(0.10)
            : lightState.coreColor.opacity(0.30)

        return VStack(spacing: 10) {
            // Hero connection card
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(lightState.coreColor)
                            .frame(width: 8.5, height: 8.5)
                            .shadow(color: lightState.glowColor.opacity(0.75), radius: 5)
                            .opacity(appState.isBusy && pulseActive ? 0.35 : 1.0)

                        Text(appState.statusText)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.2), value: appState.statusText)
                    }

                    Text(appState.diagnostics.phaseMessage ?? appState.detailText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.66))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.2), value: appState.diagnostics.phaseMessage ?? appState.detailText)

                    HStack(spacing: 7) {
                        EndpointBadge(darkSurface: true)

                        if settings.macSystemProxy {
                            Text("System Proxy")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.50))
                        }
                    }
                    .padding(.top, 2)
                }

                Spacer(minLength: 8)

                TactilePowerButton(
                    state: lightState,
                    isRunning: appState.isRunning,
                    isBusy: appState.isBusy,
                    size: 56,
                    darkSurface: true
                ) {
                    appState.toggle()
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.065))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(cardBorderColor, lineWidth: 1)
                    )
            )

            // Interactive diagnostics strip
            diagnosticsRow

            // Optional Safari Setup banner
            if appState.diagnostics.needsSafariSetup {
                compactSafariBanner
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
    }

    private var diagnosticsRow: some View {
        HStack(spacing: 8) {
            diagnosticChip(
                label: "Proxy",
                state: proxyChipState,
                help: proxyChipHelp
            )
            diagnosticChip(
                label: "Safari",
                state: safariChipState,
                help: safariChipHelp,
                action: appState.diagnostics.needsSafariSetup ? { Task { await appState.setupSafari() } } : nil
            )
            diagnosticChip(
                label: "QUIC Block",
                state: quicChipState,
                help: quicChipHelp
            )
        }
    }

    private enum ChipState {
        case good, warn, error, neutral

        var color: Color {
            switch self {
            case .good:    return SpoofLightState.connected.coreColor
            case .warn:    return SpoofLightState.idle.coreColor
            case .error:   return SpoofLightState.error.coreColor
            case .neutral: return .white.opacity(0.35)
            }
        }

        var icon: String {
            switch self {
            case .good:    return "checkmark.circle.fill"
            case .warn:    return "exclamationmark.triangle.fill"
            case .error:   return "xmark.circle.fill"
            case .neutral: return "circle.dotted"
            }
        }
    }

    private var proxyChipState: ChipState {
        if let test = appState.diagnostics.proxyTest {
            return test.ok ? .good : .error
        }
        if appState.lastError != nil { return .error }
        return appState.isRunning ? .good : .neutral
    }

    private var proxyChipHelp: String {
        if let test = appState.diagnostics.proxyTest { return test.message }
        if let err = appState.lastError { return err }
        return appState.isRunning ? "Listening on \(SpoofDPIProcess.address):\(SpoofDPIProcess.port)" : "Proxy is idle"
    }

    private var safariChipState: ChipState {
        if let using = appState.diagnostics.safariUsingProxy {
            return using ? .good : .warn
        }
        return .neutral
    }

    private var safariChipHelp: String {
        if let using = appState.diagnostics.safariUsingProxy {
            return using ? "Safari is routing through SpoofDPI" : "Safari may be bypassing the proxy — click to retry setup"
        }
        return "Safari verification runs when System Proxy connects"
    }

    private var quicChipState: ChipState {
        if let blocked = appState.diagnostics.quicBlocked {
            return blocked ? .good : .warn
        }
        return settings.quicBlockInstalled ? .good : .neutral
    }

    private var quicChipHelp: String {
        if let blocked = appState.diagnostics.quicBlocked {
            return blocked ? "UDP/443 QUIC firewall rule active" : "QUIC block not installed"
        }
        return settings.quicBlockInstalled ? "UDP/443 QUIC block installed" : "QUIC block not installed"
    }

    @ViewBuilder
    private func diagnosticChip(
        label: String,
        state: ChipState,
        help: String,
        action: (() -> Void)? = nil
    ) -> some View {
        let chip = HStack(spacing: 5) {
            Image(systemName: state.icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(state.color)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.white.opacity(state == .neutral ? 0.50 : 0.88))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6.5)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
        .animation(.easeInOut(duration: 0.25), value: state)

        if let action {
            Button(action: action) {
                chip
            }
            .buttonStyle(TactilePressStyle(pressedScale: 0.96))
            .help(help)
        } else {
            chip
                .help(help)
        }
    }

    private var compactSafariBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(SpoofLightState.idle.coreColor)
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 2) {
                Text("Safari setup needed")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Safari may be bypassing via QUIC.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.65))
            }

            Spacer(minLength: 4)

            Button("Fix") {
                Task { await appState.setupSafari() }
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
            .disabled(appState.isBusy)

            Button("Network") {
                appState.openNetworkSettings()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.orange.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.32), lineWidth: 1)
                )
        )
    }

    // MARK: - Expanded Settings Tab

    private var expandedSettingsBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Smooth sliding pill sub-tabs
            HStack(spacing: 3) {
                ForEach(NotchSettingsTab.allCases) { tab in
                    let selected = settingsTab == tab
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                            settingsTab = tab
                        }
                    } label: {
                        Text(tab.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(selected ? .white : .white.opacity(0.55))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background {
                                if selected {
                                    Capsule(style: .continuous)
                                        .fill(Color.white.opacity(0.17))
                                        .matchedGeometryEffect(id: "notchSettingsTab", in: settingsTabNS)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Color.white.opacity(0.06), in: Capsule(style: .continuous))

            ZStack(alignment: .topLeading) {
                switch settingsTab {
                case .proxy:
                    notchProxySettings
                        .transition(.opacity)
                case .general:
                    notchGeneralSettings
                        .transition(.opacity)
                case .updates:
                    notchUpdateSettings
                        .transition(.opacity)
                case .tools:
                    notchToolsSettings
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: settingsTab)
            .frame(maxWidth: .infinity, minHeight: 158, alignment: .topLeading)
        }
    }

    private var notchProxySettings: some View {
        darkPanel {
            darkToggleRow(
                "System proxy",
                subtitle: "Route Safari and macOS apps through 127.0.0.1:8080",
                isOn: $settings.macSystemProxy
            )
        }
    }

    private var notchGeneralSettings: some View {
        darkPanel {
            HStack(spacing: 8) {
                Text("Interface")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                ModeSwitcherBar(darkSurface: true, showLabels: true)
            }
            .frame(minHeight: 28)

            darkDivider

            darkToggleRow("Open notch on hover", isOn: $settings.notchOpenOnHover)

            darkDivider

            darkToggleRow("Start at login", isOn: $settings.startAtLogin)
                .onChange(of: settings.startAtLogin) { _, enabled in
                    LoginItemManager.setEnabled(enabled)
                }

            darkDivider

            darkToggleRow("Show Dock icon", isOn: $settings.showDockIcon)
        }
    }

    private var notchUpdateSettings: some View {
        darkPanel {
            VStack(alignment: .leading, spacing: 7) {
                Text("Check frequency")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)

                HStack(spacing: 4) {
                    ForEach(UpdateFrequency.allCases) { frequency in
                        let selected = settings.updateFrequency == frequency
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                settings.updateFrequency = frequency
                            }
                        } label: {
                            Text(frequency.title)
                                .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? .white : .white.opacity(0.60))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? Color.accentColor : Color.white.opacity(0.08))
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(TactilePressStyle(pressedScale: 0.96))
                    }
                }
            }
            .padding(.vertical, 2)

            darkDivider

            HStack {
                Button("Check for Updates") {
                    UpdateController.shared.checkForUpdates()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Text("v\(appVersion)")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(minHeight: 28)
        }
    }

    private var notchToolsSettings: some View {
        darkPanel {
            Button {
                Task {
                    isWorking = true
                    dnsMessage = await appState.flushDNS()
                    isWorking = false
                }
            } label: {
                darkActionRow("Flush DNS Cache", id: "dns", message: dnsMessage)
            }
            .buttonStyle(.plain)
            .disabled(isWorking)

            darkDivider

            Button {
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
            } label: {
                darkActionRow(
                    "Remove QUIC Block",
                    id: "quic",
                    destructive: true,
                    message: quicMessage
                )
            }
            .buttonStyle(.plain)
            .disabled(isWorking || !settings.quicBlockInstalled)
            .opacity(settings.quicBlockInstalled ? 1 : 0.45)

            darkDivider

            Button {
                appState.openNetworkSettings()
            } label: {
                darkActionRow("Open Network Settings", id: "net", message: nil)
            }
            .buttonStyle(.plain)
        }
    }

    private func darkPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.065))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                )
        )
    }

    private var darkDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.09))
            .frame(height: 0.75)
            .padding(.vertical, 4)
    }

    private func darkToggleRow(_ title: String, subtitle: String? = nil, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(.green)
        }
        .frame(minHeight: 26)
    }

    private func darkActionRow(_ title: String, id: String, destructive: Bool = false, message: String?) -> some View {
        let isHovered = hoveredAction == id
        return HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(destructive ? Color.red.opacity(0.92) : Color.white)
            Spacer()
            if let message {
                Text(message)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(isHovered ? 0.75 : 0.35))
                    .offset(x: isHovered ? 2 : 0)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(isHovered ? 0.08 : 0.0))
        )
        .contentShape(Rectangle())
        .onHover { over in
            withAnimation(.easeOut(duration: 0.14)) {
                hoveredAction = over ? id : (hoveredAction == id ? nil : hoveredAction)
            }
        }
    }

    // MARK: - Footer

    private var expandedFooter: some View {
        HStack(spacing: 8) {
            Text("v\(shortVersion)")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.38))

            ModeSwitcherBar(darkSurface: true, showLabels: false)

            Spacer()

            Button("Quit") {
                appState.quitApp()
            }
            .buttonStyle(TactilePressStyle(pressedScale: 0.94))
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(hoveredAction == "quit" ? Color.red.opacity(0.9) : .white.opacity(0.58))
            .onHover { over in
                withAnimation(.easeOut(duration: 0.14)) {
                    hoveredAction = over ? "quit" : (hoveredAction == "quit" ? nil : hoveredAction)
                }
            }
        }
    }

    private var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }
}
