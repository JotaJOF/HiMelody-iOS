import SwiftUI

enum RootTab {
    case search
    case favorites
    case downloads
}

struct RootView: View {
    @EnvironmentObject private var player: PlayerService
    @State private var tab: RootTab = .search
    @State private var showPlayer = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                SearchView(showPlayer: $showPlayer)
                    .opacity(tab == .search ? 1 : 0)
                    .allowsHitTesting(tab == .search)
                FavoritesView(showPlayer: $showPlayer)
                    .opacity(tab == .favorites ? 1 : 0)
                    .allowsHitTesting(tab == .favorites)
                DownloadsView(showPlayer: $showPlayer)
                    .opacity(tab == .downloads ? 1 : 0)
                    .allowsHitTesting(tab == .downloads)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if player.current != nil {
                MiniPlayer(showPlayer: $showPlayer)
            }

            tabBar
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .sheet(isPresented: $showPlayer) {
            PlayerView()
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(.search, title: "Buscar", icon: "magnifyingglass")
            tabButton(.favorites, title: "Favoritos", icon: "heart.fill")
            tabButton(.downloads, title: "Descargas", icon: "arrow.down.circle.fill")
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Color(.systemBackground))
    }

    private func tabButton(_ value: RootTab, title: String, icon: String) -> some View {
        Button {
            tab = value
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                Text(title)
                    .font(.caption2)
            }
            .foregroundColor(tab == value ? Color.brand : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
