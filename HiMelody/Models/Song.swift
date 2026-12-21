import Foundation

struct Song: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var artist: String
    var duration: Int?
    var thumbnail: String

    var durationText: String? {
        guard let duration, duration > 0 else { return nil }
        let minutes = duration / 60
        let seconds = duration % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var artworkURL: URL? {
        var value = thumbnail
        if value.isEmpty {
            value = "https://i.ytimg.com/vi/\(id)/mqdefault.jpg"
        }
        if let range = value.range(of: "=w") {
            value = String(value[..<range.lowerBound]) + "=w300-h300-l90-rj"
        }
        return URL(string: value)
    }
}
