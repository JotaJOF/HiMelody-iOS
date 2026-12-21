import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @Binding var showPlayer: Bool

    var body: some View {
        NavigationStack {
            Group {
                if downloads.downloaded.isEmpty && downloads.activeList.isEmpty {
                    emptyState
                } else {
                    List {
                        if let error = downloads.lastError {
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.red)
                                .listRowSeparator(.hidden)
                        }
                        if !downloads.activeList.isEmpty {
                            Section("Descargando") {
                                ForEach(downloads.activeList) { song in
                                    HStack(spacing: 12) {
                                        RemoteImage(url: song.artworkURL)
                                            .frame(width: 44, height: 44)
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(song.title)
                                                .font(.subheadline)
                                                .lineLimit(1)
                                            ProgressView(value: downloads.active[song.id] ?? 0)
                                        }
                                        Button {
                                            downloads.cancel(song.id)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        if !downloads.downloaded.isEmpty {
                            Section("Listas para escuchar sin internet") {
                                ForEach(downloads.downloaded) { song in
                                    SongRow(song: song, songs: downloads.downloaded, showPlayer: $showPlayer)
                                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                                        .swipeActions(edge: .trailing) {
                                            Button(role: .destructive) {
                                                downloads.delete(song.id)
                                            } label: {
                                                Label("Borrar", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Descargas")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No tienes descargas")
                .font(.headline)
            Text("Toca la flecha de una cancion para descargarla y escucharla sin internet.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
