import SwiftUI
import Combine

final class SearchModel: ObservableObject {
    @Published var query: String = ""
    @Published var results: [Song] = []
    @Published var isLoading = false
    @Published var errorText: String?

    @MainActor
    func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            results = []
            errorText = nil
            return
        }
        isLoading = true
        errorText = nil
        do {
            let songs = try await InnerTube.shared.search(query: text)
            results = songs
            if songs.isEmpty {
                errorText = "No se encontraron resultados."
            }
        } catch {
            results = []
            errorText = "No hay conexion con YouTube. Intenta de nuevo."
        }
        isLoading = false
    }

    @MainActor
    func clear() {
        results = []
        errorText = nil
    }
}

struct SearchView: View {
    @EnvironmentObject private var library: LibraryStore
    @StateObject private var model = SearchModel()
    @Binding var showPlayer: Bool

    private let suggestions = [
        "Bad Bunny", "Peso Pluma", "Shakira", "Rock en espanol",
        "Musica relajante", "Sonidos de lluvia", "White noise"
    ]

    var body: some View {
        NavigationStack {
            List {
                if model.isLoading {
                    HStack {
                        Spacer()
                        ProgressView("Buscando...")
                        Spacer()
                    }
                    .listRowSeparator(.hidden)
                } else if !model.results.isEmpty {
                    Section {
                        ForEach(model.results) { song in
                            SongRow(song: song, songs: model.results, showPlayer: $showPlayer)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                        }
                    } header: {
                        Text("\(model.results.count) canciones")
                    }
                } else {
                    if let error = model.errorText {
                        Text(error)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .listRowSeparator(.hidden)
                    }
                    if !library.recents.isEmpty {
                        Section {
                            ForEach(library.recents) { song in
                                SongRow(song: song, songs: library.recents, showPlayer: $showPlayer)
                                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                            }
                        } header: {
                            HStack {
                                Text("Recientes")
                                Spacer()
                                Button("Borrar") {
                                    library.clearRecents()
                                }
                                .font(.caption)
                            }
                        }
                    }
                    Section("Sugerencias") {
                        ForEach(suggestions, id: \.self) { text in
                            Button {
                                model.query = text
                                Task { await model.search() }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundColor(.secondary)
                                    Text(text)
                                        .foregroundColor(.primary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("HiMelody")
            .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Busca canciones o artistas")
            .onSubmit(of: .search) {
                Task { await model.search() }
            }
            .onChange(of: model.query) { newValue in
                if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    model.clear()
                }
            }
        }
    }
}
