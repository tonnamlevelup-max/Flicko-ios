import SwiftUI

enum AppTab: Hashable {
    case home
    case discover
    case inbox
    case profile
}

/// โครงหลัก: เนื้อหาแต่ละแท็บ + แถบล่างแบบกำหนดเอง (มีปุ่ม + ตรงกลาง)
struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var loc: Localizer
    @Environment(\.scenePhase) private var scenePhase

    @State private var tab: AppTab = .home
    @State private var showCreate: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // Home อยู่ตลอดเพื่อจำตำแหน่งฟีด แค่ซ่อนและหยุดเล่นเมื่ออยู่แท็บอื่น
                HomeView(isActive: homeIsActive, onSearch: { tab = .discover })
                    .opacity(tab == .home ? 1 : 0)
                    .allowsHitTesting(tab == .home)

                if tab == .discover {
                    DiscoverView()
                }
                if tab == .inbox {
                    InboxView()
                }
                if tab == .profile {
                    NavigationStack {
                        ProfileView(userID: store.myID)
                            .navigationDestination(for: ProfileRoute.self) { route in
                                ProfileView(userID: route.userID)
                            }
                            .feedRouteDestinations()
                    }
                }
            }
            BottomTabBar(selection: $tab, onCreate: { showCreate = true })
        }
        .background(Color.black.ignoresSafeArea())
        .fullScreenCover(isPresented: $showCreate) {
            CreateView()
                .flickoEnvironment(store: store, localizer: loc)
        }
    }

    private var homeIsActive: Bool {
        tab == .home && scenePhase == .active && !showCreate
    }
}

struct BottomTabBar: View {
    @Binding var selection: AppTab
    let onCreate: () -> Void

    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var inbox: InboxStore

    var body: some View {
        HStack(spacing: 0) {
            item(.home, icon: "house", selectedIcon: "house.fill", title: loc.t("tab.home"))
            item(.discover, icon: "magnifyingglass", selectedIcon: "magnifyingglass", title: loc.t("tab.discover"))
            CreateButton(action: onCreate)
                .frame(maxWidth: .infinity)
            item(.inbox, icon: "tray", selectedIcon: "tray.fill", title: loc.t("tab.inbox"), badge: inbox.badgeCount)
            item(.profile, icon: "person", selectedIcon: "person.fill", title: loc.t("tab.profile"))
        }
        .padding(.top, 7)
        .padding(.bottom, 3)
        .background(Color.black.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.divider)
                .frame(height: 0.5)
        }
    }

    private func item(_ tab: AppTab, icon: String, selectedIcon: String, title: String, badge: Int = 0) -> some View {
        let selected: Bool = selection == tab
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: selected ? selectedIcon : icon)
                    .font(.system(size: 21, weight: selected ? .semibold : .regular))
                    .frame(height: 24)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text(badge > 99 ? "99+" : "\(badge)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 17, minHeight: 17)
                                .background(Capsule().fill(Theme.brand))
                                .offset(x: 12, y: -6)
                        }
                    }
                Text(title)
                    .font(.system(size: 10, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// ปุ่ม + สร้างคลิป สไตล์ของ Flicko (ไล่สีแบรนด์)
struct CreateButton: View {
    let action: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.brandGradient)
                .frame(width: 48, height: 32)
                .overlay {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("create.title")))
    }
}
