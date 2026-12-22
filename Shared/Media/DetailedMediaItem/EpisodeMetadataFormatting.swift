import Foundation

extension String {
    var detailedEpisodeMetadata: (season: String, episode: String?) {
        let normalized = replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let pattern = #"^(\d+\s+сезон)\s+(\d+\s+серия)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return (normalized, nil)
        }

        let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
        guard let match = regex.firstMatch(in: normalized, range: range),
              let seasonRange = Range(match.range(at: 1), in: normalized) else {
            return (normalized, nil)
        }

        let season = String(normalized[seasonRange])
        let episode = Range(match.range(at: 2), in: normalized).map { String(normalized[$0]) }
        return (season, episode)
    }
}
