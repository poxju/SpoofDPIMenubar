import AppKit
import SwiftUI

private enum MainTab: String, CaseIterable, Identifiable {
    case status
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .status: return "Status"
        case .settings: return "Settings"
        }
    }
}

struct MenuBarPopoverView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var settings = SettingsStore.shared
    @State private var mainTab: MainTab = .status
    @State private var layoutTick = 0

    private var lightState: SpoofLightState {
        SpoofLightState.from(appState: appState)
    }

    var body: some View {
        let _ = layoutTick
        let width = PopoverLayout.width
        let contentHeight = PopoverLayout.contentHeight
        let padding = PopoverLayout.horizontalPadding

        VStack(spacing: 0) {
            header
                .padding(.horizontal, padding)
                .padding(.top, 14)
                .padding(.bottom, 10)

            PillTabBar(selection: $mainTab, title: \.title)
                .padding(.horizontal, padding)
                .padding(.bottom, 10)

            Divider().opacity(0.6)

            ZStack(alignment: .top) {
                switch mainTab {
                case .status:
                    statusTab(contentHeight: contentHeight, padding: padding)
                        .transition(.opacity.combined(with: .offset(y: 4)))
                case .settings:
                    SettingsView()
                        .frame(maxWidth: .infinity, minHeight: contentHeight, maxHeight: contentHeight, alignment: .top)
                        .transition(.opacity.combined(with: .offset(y: 4)))
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: mainTab)
            .frame(maxWidth: .infinity, minHeight: contentHeight, maxHeight: contentHeight, alignment: .top)

            Divider().opacity(0.6)

            footer
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
        .frame(width: width)
        .onAppear(perform: refreshLayout)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            refreshLayout()
        }
        .onChange(of: settings.updateFrequency) { _, frequency in
            UpdateController.shared.applyFrequency(frequency)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image("MenuBarIcon")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 17, height: 17)
                .foregroundStyle(lightState.coreColor)

            Text("SpoofDPI")
                .font(.system(size: PopoverLayout.titleSize, weight: .bold))
        }
        .frame(maxWidth: .infinity)
    }

    private func statusTab(contentHeight: CGFloat, padding: CGFloat) -> some View {
        VStack(spacing: contentHeight < 200 ? 10 : 14) {
            Spacer(minLength: 4)

            TactilePowerButton(
                state: lightState,
                isRunning: appState.isRunning,
                isBusy: appState.isBusy,
                size: contentHeight < 200 ? 58 : 66,
                darkSurface: false
            ) {
                appState.toggle()
            }

            statusInfo
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)

            if appState.diagnostics.needsSafariSetup {
                SetupBannerView()
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }

            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, minHeight: contentHeight, maxHeight: contentHeight)
        .padding(.horizontal, padding)
        .padding(.vertical, 10)
    }

    private var statusInfo: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Circle()
                    .fill(lightState.coreColor)
                    .frame(width: 9.5, height: 9.5)
                    .shadow(color: lightState.glowColor.opacity(0.6), radius: 4)

                Text(appState.statusText)
                    .font(PopoverLayout.statusTitleFont)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: appState.statusText)
            }

            Text(appState.diagnostics.phaseMessage ?? appState.detailText)
                .font(PopoverLayout.statusDetailFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: appState.diagnostics.phaseMessage ?? appState.detailText)

            EndpointBadge(darkSurface: false)
                .padding(.top, 1)

            if hasSecondaryDiagnostics {
                VStack(spacing: 3) {
                    if let proxy = appState.diagnostics.proxyTest, !proxy.ok {
                        Text(proxy.message)
                            .font(PopoverLayout.statusSecondaryFont)
                            .foregroundStyle(SpoofLightState.error.surfaceTextColor)
                            .multilineTextAlignment(.center)
                    }

                    if let safari = appState.diagnostics.safariUsingProxy {
                        Text(safari ? "Safari is using the proxy" : "Safari is not using the proxy")
                            .font(PopoverLayout.statusSecondaryFont)
                            .foregroundStyle(safari ? AnyShapeStyle(.secondary) : AnyShapeStyle(SpoofLightState.idle.surfaceTextColor))
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.25), value: appState.diagnostics)
    }

    private var hasSecondaryDiagnostics: Bool {
        (appState.diagnostics.proxyTest?.ok == false)
            || appState.diagnostics.safariUsingProxy != nil
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("v\(appVersion)")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            ModeSwitcherBar(darkSurface: false, showLabels: false)

            Spacer()

            Button("Quit", role: .destructive) {
                appState.quitApp()
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .foregroundStyle(.secondary)
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private func refreshLayout() {
        layoutTick &+= 1
    }
}
