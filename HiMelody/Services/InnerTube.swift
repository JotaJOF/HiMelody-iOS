import Foundation

enum InnerTubeError: LocalizedError {
    case http(Int)
    case notPlayable(String)
    case noAudio

    var errorDescription: String? {
        switch self {
        case .http(let code):
            return "Error de conexion (\(code))."
        case .notPlayable(let reason):
            return "No se puede reproducir: \(reason)"
        case .noAudio:
            return "Este video no tiene audio disponible."
        }
    }
}

/// Cliente de la API interna de YouTube (InnerTube).
/// Busca con el cliente WEB_REMIX (YouTube Music) y saca el audio con ANDROID_VR.
final class InnerTube {
    static let shared = InnerTube()

    private let session: URLSession
    private let musicKey = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"
    private let vrKey = "AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30"
    private let songsFilter = "EgWKAQIIAWoMEAMQBBAJEAoQBRAV"

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        session = URLSession(configuration: config)
    }

    // MARK: - Busqueda

    func search(query: String) async throws -> [Song] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let songs = try await musicSearch(query: trimmed)
        if !songs.isEmpty { return songs }
        return try await videoSearch(query: trimmed)
    }

    private func musicSearch(query: String) async throws -> [Song] {
        let body: [String: Any] = [
            "context": ["client": [
                "clientName": "WEB_REMIX",
                "clientVersion": "1.20220918",
                "hl": "es",
                "gl": "MX"
            ]],
            "query": query,
            "params": songsFilter
        ]
        let json = try await post(
            urlString: "https://music.youtube.com/youtubei/v1/search?key=\(musicKey)&prettyPrint=false",
            body: body,
            headers: ["User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)"]
        )
        var songs: [Song] = []
        var seen = Set<String>()
        for shelf in findDictionaries(in: json, key: "musicShelfRenderer") {
            guard let contents = shelf["contents"] as? [[String: Any]] else { continue }
            for item in contents {
                guard let renderer = item["musicResponsiveListItemRenderer"] as? [String: Any] else { continue }
                guard let song = parseMusicItem(renderer) else { continue }
                if seen.insert(song.id).inserted { songs.append(song) }
            }
        }
        return songs
    }

    private func videoSearch(query: String) async throws -> [Song] {
        let body: [String: Any] = [
            "context": ["client": [
                "clientName": "WEB",
                "clientVersion": "2.20241202.00.00",
                "hl": "es",
                "gl": "MX"
            ]],
            "query": query
        ]
        let json = try await post(
            urlString: "https://www.youtube.com/youtubei/v1/search?key=\(musicKey)&prettyPrint=false",
            body: body,
            headers: ["User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"]
        )
        var songs: [Song] = []
        var seen = Set<String>()
        for video in findDictionaries(in: json, key: "videoRenderer") {
            guard let id = video["videoId"] as? String, seen.insert(id).inserted else { continue }
            let title = joinedText(video["title"])
            let artist = joinedText(video["ownerText"])
            let length = (video["lengthText"] as? [String: Any])?["simpleText"] as? String ?? ""
            let thumbs = ((video["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]) ?? []
            let thumb = thumbs.last?["url"] as? String ?? "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"
            songs.append(Song(
                id: id,
                title: title.isEmpty ? "Sin titulo" : title,
                artist: artist.isEmpty ? "YouTube" : artist,
                duration: parseDuration(length),
                thumbnail: thumb
            ))
        }
        return songs
    }

    private func parseMusicItem(_ renderer: [String: Any]) -> Song? {
        guard let videoId = (renderer["playlistItemData"] as? [String: Any])?["videoId"] as? String else {
            return nil
        }
        let columns = renderer["flexColumns"] as? [[String: Any]] ?? []
        guard !columns.isEmpty else { return nil }

        let titleRuns = columnRuns(columns[0])
        let title = titleRuns.compactMap { $0["text"] as? String }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var artistParts: [String] = []
        var duration: Int?
        if columns.count > 1 {
            for run in columnRuns(columns[1]) {
                let text = run["text"] as? String ?? ""
                if text.contains("\u{2022}") { break }
                artistParts.append(text)
                if duration == nil, let parsed = parseDuration(text) {
                    duration = parsed
                }
            }
        }
        let artist = artistParts.joined().trimmingCharacters(in: .whitespacesAndNewlines)

        var thumb = "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg"
        if let thumbnail = renderer["thumbnail"] as? [String: Any],
           let musicThumb = thumbnail["musicThumbnailRenderer"] as? [String: Any],
           let inner = musicThumb["thumbnail"] as? [String: Any],
           let thumbs = inner["thumbnails"] as? [[String: Any]],
           let last = thumbs.last?["url"] as? String {
            thumb = last
        }

        return Song(
            id: videoId,
            title: title,
            artist: artist.isEmpty ? "YouTube" : artist,
            duration: duration,
            thumbnail: thumb
        )
    }

    private func columnRuns(_ column: [String: Any]) -> [[String: Any]] {
        guard let inner = column["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any],
              let text = inner["text"] as? [String: Any],
              let runs = text["runs"] as? [[String: Any]] else {
            return []
        }
        return runs
    }

    private func joinedText(_ value: Any?) -> String {
        guard let dict = value as? [String: Any] else { return "" }
        if let runs = dict["runs"] as? [[String: Any]] {
            return runs.compactMap { $0["text"] as? String }.joined()
        }
        return dict["simpleText"] as? String ?? ""
    }

    private func parseDuration(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(":"), trimmed.count <= 8 else { return nil }
        let parts = trimmed.split(separator: ":").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        var total = 0
        for part in parts {
            total = total * 60 + (part ?? 0)
        }
        return total > 0 ? total : nil
    }

    // MARK: - Audio

    func streamURL(for videoId: String) async throws -> URL {
        var lastReason = "Error desconocido"
        let versions = ["1.56.21", "1.61.10", "1.65.10"]
        for version in versions {
            let userAgent = "com.google.android.apps.youtube.vr.oculus/\(version) (Linux; U; Android 12; GB) gzip"
            let body: [String: Any] = [
                "context": ["client": [
                    "clientName": "ANDROID_VR",
                    "clientVersion": version,
                    "androidSdkVersion": 32,
                    "osName": "Android",
                    "osVersion": "12",
                    "hl": "es",
                    "gl": "US",
                    "userAgent": userAgent
                ]],
                "videoId": videoId,
                "contentCheckOk": true,
                "racyCheckOk": true
            ]
            do {
                let json = try await post(
                    urlString: "https://www.youtube.com/youtubei/v1/player?key=\(vrKey)&prettyPrint=false",
                    body: body,
                    headers: ["User-Agent": userAgent]
                )
                let status = (json["playabilityStatus"] as? [String: Any])?["status"] as? String ?? ""
                if status != "OK" {
                    let reason = (json["playabilityStatus"] as? [String: Any])?["reason"] as? String ?? status
                    lastReason = reason.isEmpty ? "Video no disponible" : reason
                    continue
                }
                let formats = ((json["streamingData"] as? [String: Any])?["adaptiveFormats"] as? [[String: Any]]) ?? []
                let audio = formats.filter { format in
                    let mime = format["mimeType"] as? String ?? ""
                    return mime.hasPrefix("audio/mp4") && (format["url"] as? String) != nil
                }
                let chosen = audio.first(where: { ($0["itag"] as? Int) == 140 }) ?? audio.first
                guard let chosen, let urlString = chosen["url"] as? String, let url = URL(string: urlString) else {
                    lastReason = "Sin audio disponible"
                    continue
                }
                return url
            } catch {
                lastReason = error.localizedDescription
            }
        }
        throw InnerTubeError.notPlayable(lastReason)
    }

    /// Las URLs de audio de YouTube cortan la descarga en ~1.9 MB si no llevan el rango.
    static func downloadURL(from streamURL: URL) -> URL {
        guard var components = URLComponents(url: streamURL, resolvingAgainstBaseURL: false) else {
            return streamURL
        }
        var items = components.queryItems ?? []
        items.removeAll { $0.name == "range" }
        items.append(URLQueryItem(name: "range", value: "0-99999999"))
        components.queryItems = items
        return components.url ?? streamURL
    }

    // MARK: - HTTP

    private func post(urlString: String, body: [String: Any], headers: [String: String]) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw InnerTubeError.http(0) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw InnerTubeError.http(http.statusCode)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InnerTubeError.http(0)
        }
        return json
    }

    private func findDictionaries(in value: Any, key: String) -> [[String: Any]] {
        var result: [[String: Any]] = []
        if let dict = value as? [String: Any] {
            for (k, v) in dict {
                if k == key, let d = v as? [String: Any] {
                    result.append(d)
                } else {
                    result.append(contentsOf: findDictionaries(in: v, key: key))
                }
            }
        } else if let array = value as? [Any] {
            for item in array {
                result.append(contentsOf: findDictionaries(in: item, key: key))
            }
        }
        return result
    }
}
