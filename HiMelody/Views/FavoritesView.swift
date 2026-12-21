import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject private var library: LibraryStore
    @Binding var showPlayer: Bool

    var body: some View {
        NavigationStack {
            Group {
                if library.favorites.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(library.favorites) { song in
                            SongRow(song: song, songs: library.favorites, showPlayer: $showPlayer)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        library.toggleFavorite(song)
                                    } label: {
                                        Label("Quitar", systemImage: "heart.slash")
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Favoritos")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("Aun no tienes favoritos")
                .font(.headline)
            Text("Toca el corazon de una cancion para guardarla aqui.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
