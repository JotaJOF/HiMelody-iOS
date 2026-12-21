import SwiftUI

struct MiniPlayer: View {
    @EnvironmentObject private var player: PlayerService
    @EnvironmentObject private var library: LibraryStore
    @Binding var showPlayer: Bool

    var body: some View {
        if let song = player.current {
            HStack(spacing: 10) {
                Button {
                    showPlayer = true
                } label: {
                    HStack(spacing: 10) {
                        RemoteImage(url: song.artworkURL)
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Text(song.artist)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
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
                        .font(.system(size: 18))
                        .foregroundColor(library.isFavorite(song) ? Color.brand : .secondary)
                        .frame(width: 30, height: 40)
                }
                .buttonStyle(.plain)

                Button {
                    player.toggle()
                } label: {
                    if player.isLoading {
                        ProgressView()
                            .frame(width: 30, height: 40)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.primary)
                            .frame(width: 30, height: 40)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                        .frame(width: 28, height: 40)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
    }
}
