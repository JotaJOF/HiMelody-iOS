import SwiftUI

struct SongRow: View {
    @EnvironmentObject private var player: PlayerService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    let song: Song
    let songs: [Song]
    @Binding var showPlayer: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button {
                library.addRecent(song)
                player.play(song, in: songs)
                showPlayer = true
            } label: {
                HStack(spacing: 12) {
                    RemoteImage(url: song.artworkURL)
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 4) {
                            Text(song.artist)
                                .lineLimit(1)
                            if let text = song.durationText {
                                Text("\u{00B7} \(text)")
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                library.toggleFavorite(song)
            } label: {
                Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart")
                    .foregroundColor(library.isFavorite(song) ? Color.brand : .secondary)
                    .frame(width: 28, height: 44)
            }
            .buttonStyle(.plain)

            downloadButton
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button {
                library.toggleFavorite(song)
            } label: {
                Label(
                    library.isFavorite(song) ? "Quitar de favoritos" : "Anadir a favoritos",
                    systemImage: library.isFavorite(song) ? "heart.slash" : "heart"
                )
            }
            if downloads.isDownloaded(song.id) {
                Button(role: .destructive) {
                    downloads.delete(song.id)
                } label: {
                    Label("Borrar descarga", systemImage: "trash")
                }
            } else {
                Button {
                    downloads.start(song)
                } label: {
                    Label("Descargar", systemImage: "arrow.down.circle")
                }
            }
        }
    }

    @ViewBuilder
    private var downloadButton: some View {
        if downloads.isDownloaded(song.id) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .frame(width: 28, height: 44)
        } else if let progress = downloads.active[song.id] {
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.05, progress)))
                    .stroke(Color.brand, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "xmark")
                    .font(.system(size: 8))
                    .foregroundColor(.secondary)
            }
            .frame(width: 22, height: 22)
            .frame(width: 28, height: 44)
            .onTapGesture {
                downloads.cancel(song.id)
            }
        } else {
            Button {
                downloads.start(song)
            } label: {
                Image(systemName: "arrow.down.circle")
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 44)
            }
            .buttonStyle(.plain)
        }
    }
}
