import SwiftUI

struct PillTabBar<Tab: Hashable & CaseIterable & Identifiable>: View where Tab.AllCases: RandomAccessCollection {
    @Binding var selection: Tab
    let title: KeyPath<Tab, String>
    var icon: KeyPath<Tab, String>? = nil
    var compact: Bool = false

    @Namespace private var namespace
    @State private var hoveredTab: Tab?

    var body: some View {
        HStack(spacing: compact ? 2 : 4) {
            ForEach(Array(Tab.allCases)) { tab in
                tabButton(tab)
            }
        }
        .padding(3)
        .background(.quaternary.opacity(0.55), in: Capsule(style: .continuous))
    }

    private func tabButton(_ tab: Tab) -> some View {
        let selected = selection == tab
        let hovered = hoveredTab == tab

        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                selection = tab
            }
        } label: {
            Text(tab[keyPath: title])
                .font(compact ? .caption.weight(.bold) : .subheadline.weight(.bold))
                .lineLimit(1)
                .foregroundStyle(selected ? Color.primary : (hovered ? Color.primary.opacity(0.8) : Color.secondary))
                .padding(.horizontal, compact ? 8 : 14)
                .padding(.vertical, compact ? 5 : 7)
                .frame(maxWidth: .infinity)
                .background {
                    if selected {
                        Capsule(style: .continuous)
                            .fill(.background)
                            .shadow(color: .black.opacity(0.09), radius: 3, y: 1)
                            .matchedGeometryEffect(id: "pillSelection", in: namespace)
                    } else if hovered {
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
            }
        }
    }
}

struct UnderlineTabBar<Tab: Hashable & CaseIterable & Identifiable>: View where Tab.AllCases: RandomAccessCollection {
    @Binding var selection: Tab
    let title: KeyPath<Tab, String>

    @Namespace private var namespace
    @State private var hoveredTab: Tab?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Tab.allCases)) { tab in
                let selected = selection == tab
                let hovered = hoveredTab == tab

                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 6) {
                        Text(tab[keyPath: title])
                            .font(.caption.weight(.bold))
                            .foregroundStyle(selected ? Color.primary : (hovered ? Color.primary.opacity(0.8) : Color.secondary))
                            .frame(maxWidth: .infinity)

                        ZStack {
                            Capsule()
                                .fill(Color.clear)
                                .frame(height: 2)

                            if selected {
                                Capsule()
                                    .fill(Color.accentColor)
                                    .frame(height: 2)
                                    .padding(.horizontal, 6)
                                    .matchedGeometryEffect(id: "underlineSelection", in: namespace)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        hoveredTab = hovering ? tab : (hoveredTab == tab ? nil : hoveredTab)
                    }
                }
            }
        }
    }
}
