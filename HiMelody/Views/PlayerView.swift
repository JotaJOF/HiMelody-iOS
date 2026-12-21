import SwiftUI

struct PlayerView: View {
    @EnvironmentObject private var player: PlayerService
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss

    @State private var sliderValue: Double = 0
    @State private var isDragging = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.brand.opacity(0.35), Color(.systemBackground)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                topBar

                Spacer(minLength: 0)

                if let song = player.current {
                    RemoteImage(url: song.artworkURL)
                        .frame(width: 300, height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
                        .padding(.horizontal, 24)

                    VStack(spacing: 6) {
                        Text(song.title)
                            .font(.title3.weight(.bold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        Text(song.artist)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 24)

                    progressArea

                    if let error = player.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    controls

                    HStack(spacing: 24) {
                        Button {
                            library.toggleFavorite(song)
                        } label: {
                            Label(
                                library.isFavorite(song) ? "En favoritos" : "Favorito",
                                systemImage: library.isFavorite(song) ? "heart.fill" : "heart"
                            )
                            .font(.footnote.weight(.medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(library.isFavorite(song) ? Color.brand : .secondary)

                        downloadControl(song)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)
        }
        .onAppear {
            sliderValue = player.currentTime
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.title3)
                    .foregroundColor(.primary)
                    .frame(width: 44, height: 44)
            }
            Spacer()
            Text("Reproduciendo")
                .font(.footnote)
                .foregroundColor(.secondary)
            Spacer()
            Menu {
                if let song = player.current {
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
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundColor(.primary)
                    .frame(width: 44, height: 44)
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 4)
    }

    private var progressArea: some View {
        VStack(spacing: 4) {
            Slider(
                value: Binding(
                    get: { isDragging ? sliderValue : min(player.currentTime, max(player.duration, 0.1)) },
                    set: { newValue in sliderValue = newValue }
                ),
                in: 0...max(player.duration, 0.1),
                onEditingChanged: { editing in
                    if editing {
                        sliderValue = player.currentTime
                        isDragging = true
                    } else {
                        isDragging = false
                        player.seek(to: sliderValue)
                    }
                }
            )
            HStack {
                Text(formatTime(isDragging ? sliderValue : player.currentTime))
                Spacer()
                Text(formatTime(player.duration))
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.horizontal, 24)
    }

    private var controls: some View {
        HStack(spacing: 36) {
            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title2)
                    .foregroundColor(.primary)
            }
            .buttonStyle(.plain)

            Button {
                player.toggle()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.brand)
                        .frame(width: 72, height: 72)
                    if player.isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title2)
                    .foregroundColor(.primary)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func downloadControl(_ song: Song) -> some View {
        if downloads.isDownloaded(song.id) {
            Label("Descargada", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.medium))
                .foregroundColor(.green)
        } else if let progress = downloads.active[song.id] {
            HStack(spacing: 6) {
                ProgressView()
                    .scaleEffect(0.7)
                Text("Descargando \(Int(progress * 100))%")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        } else {
            Button {
                downloads.start(song)
            } label: {
                Label("Descargar", systemImage: "arrow.down.circle")
                    .font(.footnote.weight(.medium))
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
