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
        .background(Theme.background.ignoresSafeArea())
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
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: 1)
            item(.inbox, icon: "envelope", selectedIcon: "envelope.fill", title: loc.t("tab.inbox"), badge: inbox.badgeCount)
            item(.profile, icon: "person", selectedIcon: "person.fill", title: loc.t("tab.profile"))
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.divider)
                .frame(height: 0.5)
        }
        .overlay(alignment: .top) {
            // ปุ่มสร้างคลิปวงกลมนูนขึ้นมาจากแถบ (มีรอยเว้ารอบปุ่ม)
            ZStack {
                Circle()
                    .fill(Theme.surface)
                    .frame(width: 78, height: 78)
                    .overlay(
                        Circle()
                            .trim(from: 0.5, to: 1.0)
                            .stroke(Theme.divider, lineWidth: 0.5)
                    )
                CreateButton(action: onCreate)
            }
            .offset(y: -30)
        }
    }

    private func item(_ tab: AppTab, icon: String, selectedIcon: String, title: String, badge: Int = 0) -> some View {
        let selected: Bool = selection == tab
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: selected ? selectedIcon : icon)
                    .font(.system(size: 22, weight: selected ? .semibold : .light))
                    .frame(height: 26)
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
                Capsule()
                    .fill(selected ? Theme.brand : Color.clear)
                    .frame(width: 16, height: 3)
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.5))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }
}

/// ปุ่ม + สร้างคลิป: วงกลมขอบไล่สี ม่วงอมฟ้า → ฟ้า
struct CreateButton: View {
    let action: () -> Void

    @EnvironmentObject private var loc: Localizer

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Theme.brandGradient)
                    .frame(width: 62, height: 62)
                    .shadow(color: Theme.brand.opacity(0.45), radius: 10, x: 0, y: 4)
                Circle()
                    .fill(Theme.surface)
                    .frame(width: 50, height: 50)
                Circle()
                    .fill(Color.white)
                    .frame(width: 26, height: 26)
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.surface)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(loc.t("create.title")))
    }
}
