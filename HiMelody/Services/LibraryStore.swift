import Foundation
import Combine

final class LibraryStore: ObservableObject {
    @Published var favorites: [Song] = []
    @Published var recents: [Song] = []

    private let favoritesURL = AppPaths.file("favorites.json")
    private let recentsURL = AppPaths.file("recents.json")

    init() {
        favorites = AppPaths.load([Song].self, from: favoritesURL) ?? []
        recents = AppPaths.load([Song].self, from: recentsURL) ?? []
    }

    func isFavorite(_ song: Song) -> Bool {
        favorites.contains(where: { $0.id == song.id })
    }

    func toggleFavorite(_ song: Song) {
        if let index = favorites.firstIndex(where: { $0.id == song.id }) {
            favorites.remove(at: index)
        } else {
            favorites.insert(song, at: 0)
        }
        AppPaths.save(favorites, to: favoritesURL)
    }

    func addRecent(_ song: Song) {
        recents.removeAll(where: { $0.id == song.id })
        recents.insert(song, at: 0)
        if recents.count > 30 {
            recents = Array(recents.prefix(30))
        }
        AppPaths.save(recents, to: recentsURL)
    }

    func clearRecents() {
        recents = []
        AppPaths.save(recents, to: recentsURL)
    }
}
