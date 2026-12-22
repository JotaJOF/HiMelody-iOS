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
/// Busca con el cliente WEB_REMIX (YouTube Music) y saca el audio con VISIONOS y ANDROID_VR.
final class InnerTube: @unchecked Sendable {
    static let shared = InnerTube()

    private let session: URLSession
    private let fallbackSession: URLSession
    private let webKey = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"
    private let songsFilter = "EgWKAQIIAWoMEAMQBBAJEAoQBRAV"
    private let visitorKey = "himelody.visitorData"
    private let lock = NSLock()
    private var cachedVisitor: String?

    private static let browserUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    /// Perfiles de cliente que YouTube usa para dar URLs de audio directas (sin cuenta).
    /// Los datos salen de yt-dlp (visionos, android_vr, ios_producer).
    private struct Profile {
        let clientName: String
        let clientVersion: String
        let clientId: String
        let userAgent: String
        let fields: [String: Any]
    }

    private let profiles: [Profile] = [
        Profile(
            clientName: "VISIONOS",
            clientVersion: "1.02",
            clientId: "101",
            userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
            fields: [
                "deviceMake": "Apple",
                "deviceModel": "RealityDevice17,1",
                "osName": "visionOS",
                "osVersion": "26.5.23O471"
            ]
        ),
        Profile(
            clientName: "ANDROID_VR",
            clientVersion: "1.65.10",
            clientId: "28",
            userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
            fields: [
                "deviceMake": "Oculus",
                "deviceModel": "Quest 3",
                "androidSdkVersion": 32,
                "osName": "Android",
                "osVersion": "12L"
            ]
        ),
        Profile(
            clientName: "ANDROID_VR",
            clientVersion: "1.56.21",
            clientId: "28",
            userAgent: "com.google.android.apps.youtube.vr.oculus/1.56.21 (Linux; U; Android 12; GB) gzip",
            fields: [
                "androidSdkVersion": 32,
                "osName": "Android",
                "osVersion": "12"
            ]
        ),
        Profile(
            clientName: "IOS_PRODUCER",
            clientVersion: "0.147.945",
            clientId: "92",
            userAgent: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
            fields: [
                "deviceMake": "Apple",
                "deviceModel": "iPhone16,2",
                "osName": "iPhone",
                "osVersion": "18.3.2.22D82"
            ]
        )
    ]

    /// Instancias publicas de Invidious como ultimo respaldo (proxean el audio).
    private let invidiousInstances = [
        "https://inv.nadeko.net",
        "https://invidious.nerdvpn.de",
        "https://yewtu.be",
        "https://invidious.f5.si",
        "https://iv.duti.dev",
        "https://invidious.materialio.us"
    ]

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        config.httpAdditionalHeaders = ["Accept-Language": "es-MX,es;q=0.9"]
        session = URLSession(configuration: config)

        let fallbackConfig = URLSessionConfiguration.default
        fallbackConfig.timeoutIntervalForRequest = 8
        fallbackConfig.timeoutIntervalForResource = 15
        fallbackSession = URLSession(configuration: fallbackConfig)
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
            urlString: "https://music.youtube.com/youtubei/v1/search?key=\(webKey)&prettyPrint=false",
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
            urlString: "https://www.youtube.com/youtubei/v1/search?key=\(webKey)&prettyPrint=false",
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

        for attempt in 0..<2 {
            let visitor = await visitorData(forceRefresh: attempt > 0)
            var hitBotWall = false

            for profile in profiles {
                do {
                    let json = try await player(profile: profile, videoId: videoId, visitor: visitor)
                    let status = (json["playabilityStatus"] as? [String: Any])?["status"] as? String ?? ""
                    let rawReason = (json["playabilityStatus"] as? [String: Any])?["reason"] as? String ?? ""
                    if status == "OK", let url = audioURL(from: json) {
                        return url
                    }
                    let reason = rawReason.isEmpty ? (status.isEmpty ? "Video no disponible" : status) : rawReason
                    lastReason = reason
                    if status == "LOGIN_REQUIRED" && isBotWall(reason) {
                        hitBotWall = true
                        break
                    }
                } catch {
                    lastReason = error.localizedDescription
                }
            }

            // Si fue el muro de "no eres un bot", se pide un visitante nuevo y se reintenta.
            if !hitBotWall { break }
        }

        if let url = await invidiousURL(for: videoId) {
            return url
        }
        throw InnerTubeError.notPlayable(lastReason)
    }

    private func isBotWall(_ reason: String) -> Bool {
        let lower = reason.lowercased()
        return lower.contains("bot") || lower.contains("confirma que") || lower.contains("confirm you")
    }

    private func player(profile: Profile, videoId: String, visitor: String?) async throws -> [String: Any] {
        var client: [String: Any] = [
            "clientName": profile.clientName,
            "clientVersion": profile.clientVersion,
            "hl": "es",
            "gl": "MX",
            "userAgent": profile.userAgent
        ]
        for (key, value) in profile.fields {
            client[key] = value
        }
        if let visitor, !visitor.isEmpty {
            client["visitorData"] = visitor
        }
        let body: [String: Any] = [
            "context": ["client": client],
            "videoId": videoId,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        var headers: [String: String] = [
            "User-Agent": profile.userAgent,
            "X-YouTube-Client-Name": profile.clientId,
            "X-YouTube-Client-Version": profile.clientVersion,
            "Origin": "https://www.youtube.com",
            "Referer": "https://www.youtube.com/"
        ]
        if let visitor, !visitor.isEmpty {
            headers["X-Goog-Visitor-Id"] = visitor
        }
        return try await post(
            urlString: "https://www.youtube.com/youtubei/v1/player?key=\(webKey)&prettyPrint=false",
            body: body,
            headers: headers,
            timeout: 25
        )
    }

    /// Elige un audio AAC (m4a), que es lo que el reproductor de iPhone reproduce bien.
    private func audioURL(from json: [String: Any]) -> URL? {
        let formats = ((json["streamingData"] as? [String: Any])?["adaptiveFormats"] as? [[String: Any]]) ?? []
        let audio = formats.filter { format in
            let mime = format["mimeType"] as? String ?? ""
            return mime.hasPrefix("audio/mp4") && (format["url"] as? String) != nil
        }
        let chosen = audio.first(where: { ($0["itag"] as? Int) == 140 })
            ?? audio.first(where: { ($0["itag"] as? Int) == 139 })
            ?? audio.first
        guard let value = chosen?["url"] as? String, let url = URL(string: value) else {
            return nil
        }
        return url
    }

    // MARK: - Visitante (visitorData)

    private func visitorData(forceRefresh: Bool) async -> String? {
        if !forceRefresh {
            lock.lock()
            if let cached = cachedVisitor {
                lock.unlock()
                return cached
            }
            lock.unlock()
            if let stored = UserDefaults.standard.string(forKey: visitorKey), !stored.isEmpty {
                lock.lock()
                cachedVisitor = stored
                lock.unlock()
                return stored
            }
        }
        if let fresh = try? await fetchVisitorData() {
            lock.lock()
            cachedVisitor = fresh
            lock.unlock()
            UserDefaults.standard.set(fresh, forKey: visitorKey)
            return fresh
        }
        return nil
    }

    private func fetchVisitorData() async throws -> String {
        guard let url = URL(string: "https://www.youtube.com/") else { throw InnerTubeError.http(0) }
        var request = URLRequest(url: url)
        request.setValue(Self.browserUA, forHTTPHeaderField: "User-Agent")
        request.setValue("es-MX,es;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("CONSENT=YES+1", forHTTPHeaderField: "Cookie")
        let (data, _) = try await session.data(for: request)
        let html = String(decoding: data, as: UTF8.self)
        if let value = firstMatch(in: html, pattern: "\"VISITOR_DATA\":\"([^\"]+)\"") {
            return value
        }
        if let value = firstMatch(in: html, pattern: "\"visitorData\":\"([^\"]+)\"") {
            return value
        }
        throw InnerTubeError.http(0)
    }

    private func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let swiftRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[swiftRange])
    }

    // MARK: - Respaldo con Invidious

    private func invidiousURL(for videoId: String) async -> URL? {
        for base in invidiousInstances {
            guard let url = URL(string: "\(base)/api/v1/videos/\(videoId)?local=true") else { continue }
            var request = URLRequest(url: url)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await fallbackSession.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { continue }
                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                let formats = json["adaptiveFormats"] as? [[String: Any]] ?? []
                let audio = formats.filter { format in
                    let type = format["type"] as? String ?? ""
                    return type.hasPrefix("audio/mp4") && (format["url"] as? String) != nil
                }
                let chosen = audio.first(where: { format in
                    if let itag = format["itag"] as? String { return itag == "140" }
                    if let itag = format["itag"] as? Int { return itag == 140 }
                    return false
                }) ?? audio.first
                guard var value = chosen?["url"] as? String else { continue }
                if value.hasPrefix("/") {
                    value = base + value
                }
                if let resolved = URL(string: value) {
                    return resolved
                }
            } catch {
                continue
            }
        }
        return nil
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

    private func post(urlString: String, body: [String: Any], headers: [String: String], timeout: TimeInterval? = nil) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw InnerTubeError.http(0) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        if let timeout {
            request.timeoutInterval = timeout
        }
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
