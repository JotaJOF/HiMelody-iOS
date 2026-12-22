import Foundation
import Combine

/// Descarga el audio y lo guarda en el iPhone para escucharlo sin internet.
final class DownloadManager: NSObject, ObservableObject {
    static let shared = DownloadManager()

    @Published var downloaded: [Song] = []
    @Published var active: [String: Double] = [:]
    @Published var activeList: [Song] = []
    @Published var lastError: String?

    var backgroundCompletionHandler: (() -> Void)?

    private var session: URLSession!
    private var pendingSongs: [String: Song] = [:]
    private let downloadedURL = AppPaths.file("downloads.json")
    private let pendingURL = AppPaths.file("pending.json")

    override init() {
        super.init()
        downloaded = AppPaths.load([Song].self, from: downloadedURL) ?? []
        pendingSongs = AppPaths.load([String: Song].self, from: pendingURL) ?? [:]
        for song in pendingSongs.values {
            active[song.id] = 0
            activeList.append(song)
        }
        let config = URLSessionConfiguration.background(withIdentifier: "com.jotajof.himelody.downloads")
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }

    func isDownloaded(_ id: String) -> Bool {
        downloaded.contains(where: { $0.id == id })
    }

    func localURL(for id: String) -> URL? {
        let url = AppPaths.downloadFile(for: id)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func start(_ song: Song) {
        if isDownloaded(song.id) || active[song.id] != nil { return }
        active[song.id] = 0
        lastError = nil
        Task.detached(priority: .utility) { [weak self] in
            do {
                let stream = try await InnerTube.shared.streamURL(for: song.id)
                let url = InnerTube.downloadURL(from: stream)
                await MainActor.run {
                    self?.enqueue(song: song, url: url)
                }
            } catch {
                await MainActor.run {
                    self?.active.removeValue(forKey: song.id)
                    self?.activeList.removeAll(where: { $0.id == song.id })
                    self?.lastError = "No se pudo descargar \"\(song.title)\". \(error.localizedDescription)"
                }
            }
        }
    }

    func cancel(_ id: String) {
        active.removeValue(forKey: id)
        activeList.removeAll(where: { $0.id == id })
        pendingSongs.removeValue(forKey: id)
        AppPaths.save(pendingSongs, to: pendingURL)
        session.getAllTasks { tasks in
            for task in tasks where task.taskDescription == id {
                task.cancel()
            }
        }
    }

    func delete(_ id: String) {
        cancel(id)
        try? FileManager.default.removeItem(at: AppPaths.downloadFile(for: id))
        downloaded.removeAll(where: { $0.id == id })
        AppPaths.save(downloaded, to: downloadedURL)
    }

    private func enqueue(song: Song, url: URL) {
        guard active[song.id] != nil else { return }
        pendingSongs[song.id] = song
        AppPaths.save(pendingSongs, to: pendingURL)
        if !activeList.contains(where: { $0.id == song.id }) {
            activeList.append(song)
        }
        let task = session.downloadTask(with: url)
        task.taskDescription = song.id
        task.resume()
    }

    private func clearPending(_ id: String) {
        active.removeValue(forKey: id)
        activeList.removeAll(where: { $0.id == id })
        pendingSongs.removeValue(forKey: id)
        AppPaths.save(pendingSongs, to: pendingURL)
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        if totalBytesExpectedToWrite > 0 {
            active[id] = min(1.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        let destination = AppPaths.downloadFile(for: id)
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: location, to: destination)
            if let song = pendingSongs[id], !downloaded.contains(where: { $0.id == id }) {
                downloaded.insert(song, at: 0)
                AppPaths.save(downloaded, to: downloadedURL)
            }
            clearPending(id)
        } catch {
            clearPending(id)
            lastError = "No se pudo guardar la descarga."
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error, let id = task.taskDescription else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        clearPending(id)
        lastError = "No se pudo descargar. \(nsError.localizedDescription)"
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            self.backgroundCompletionHandler?()
            self.backgroundCompletionHandler = nil
        }
    }
}
