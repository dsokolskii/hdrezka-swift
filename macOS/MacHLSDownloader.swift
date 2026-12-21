#if os(macOS)
import AVFoundation
import Foundation

private struct ParsedHLSManifest {
    let preferredVariantURL: URL?
    let initializationURL: URL?
    let segmentURLs: [URL]
}

struct HLSDownloadProgress: Sendable {
    let fractionCompleted: Double
    let downloadedBytes: Int64
    let estimatedTotalBytes: Int64
    let isTotalBytesEstimated: Bool
}

private final class CancellableAssetExportSession: @unchecked Sendable {
    let value: AVAssetExportSession

    init(_ value: AVAssetExportSession) {
        self.value = value
    }
}

/// Playlist parsing, segment download and transport stream conversion.
enum MacHLSDownloader {
    static func videoRequest(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        request.setValue(ApiConstants.userAgent, forHTTPHeaderField: ApiConstants.userAgentKey)
        request.setValue("\(ConstantsApi.server)/", forHTTPHeaderField: "Referer")
        request.setValue(ConstantsApi.server, forHTTPHeaderField: "Origin")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        return request
    }

    static func hlsManifestData(
        at fileURL: URL,
        response: HTTPURLResponse,
        sourceURL: URL
    ) throws -> Data? {
        let mimeType = response.mimeType?.lowercased() ?? ""
        let hasHLSMimeType = mimeType.contains("mpegurl") || mimeType.contains("m3u8")
        let shouldInspectAsHLS = hasHLSMimeType || looksLikeHLSURL(sourceURL)

        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        let headerData = try handle.read(upToCount: 7) ?? Data()
        let hasHLSHeader = String(data: headerData, encoding: .utf8) == "#EXTM3U"

        guard shouldInspectAsHLS || hasHLSHeader else { return nil }
        let data = try Data(contentsOf: fileURL)
        guard String(data: data.prefix(7), encoding: .utf8) == "#EXTM3U" else {
            throw MacMediaDownloadError.invalidHLSManifest
        }
        return data
    }

    static func looksLikeHLSURL(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "m3u8"
            || url.absoluteString.lowercased().contains(":hls:")
    }

    static func download(
        manifestData: Data,
        manifestURL: URL,
        progress: @escaping @Sendable (HLSDownloadProgress) -> Void
    ) async throws -> URL {
        var currentData = manifestData
        var currentURL = manifestURL
        var parsedManifest: ParsedHLSManifest?

        for _ in 0..<4 {
            let manifest = try parseHLSManifest(currentData, relativeTo: currentURL)
            if let variantURL = manifest.preferredVariantURL {
                currentData = try await fetchData(from: variantURL)
                currentURL = variantURL
            } else {
                parsedManifest = manifest
                break
            }
        }

        guard let parsedManifest,
              parsedManifest.segmentURLs.isEmpty == false else {
            throw MacMediaDownloadError.emptyHLSManifest
        }

        let transportStreamURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("rezka-\(UUID().uuidString)")
            .appendingPathExtension("ts")
        guard FileManager.default.createFile(atPath: transportStreamURL.path, contents: nil) else {
            throw MacMediaDownloadError.cannotCreateTemporaryFile
        }

        do {
            let outputHandle = try FileHandle(forWritingTo: transportStreamURL)
            defer { try? outputHandle.close() }

            var downloadedBytes: Int64 = 0

            if let initializationURL = parsedManifest.initializationURL {
                let initializationData = try await fetchData(from: initializationURL)
                try Task.checkCancellation()
                try outputHandle.write(contentsOf: initializationData)
                downloadedBytes += Int64(initializationData.count)
            }

            let segmentURLs = parsedManifest.segmentURLs
            let batchSize = 4

            for batchStart in stride(from: 0, to: segmentURLs.count, by: batchSize) {
                try Task.checkCancellation()
                let batchEnd = min(batchStart + batchSize, segmentURLs.count)
                let batch = try await withThrowingTaskGroup(of: (Int, Data).self) { group in
                    for index in batchStart..<batchEnd {
                        let segmentURL = segmentURLs[index]
                        group.addTask {
                            (index, try await fetchData(from: segmentURL))
                        }
                    }

                    var values: [(Int, Data)] = []
                    for try await value in group {
                        values.append(value)
                    }
                    return values.sorted { $0.0 < $1.0 }
                }

                for (_, data) in batch {
                    try Task.checkCancellation()
                    try outputHandle.write(contentsOf: data)
                    downloadedBytes += Int64(data.count)
                }

                let fractionCompleted = Double(batchEnd) / Double(segmentURLs.count)
                let estimatedTotalBytes = fractionCompleted >= 1
                    ? downloadedBytes
                    : max(downloadedBytes, Int64(Double(downloadedBytes) / fractionCompleted))
                progress(
                    HLSDownloadProgress(
                        fractionCompleted: fractionCompleted,
                        downloadedBytes: downloadedBytes,
                        estimatedTotalBytes: estimatedTotalBytes,
                        isTotalBytesEstimated: fractionCompleted < 1
                    )
                )
            }

            return transportStreamURL
        } catch {
            MacDownloadFiles.removeTemporaryFile(transportStreamURL)
            throw error
        }
    }

    private static func parseHLSManifest(
        _ data: Data,
        relativeTo manifestURL: URL
    ) throws -> ParsedHLSManifest {
        guard let text = String(data: data, encoding: .utf8),
              text.hasPrefix("#EXTM3U") else {
            throw MacMediaDownloadError.invalidHLSManifest
        }

        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }

        if lines.contains(where: { $0.hasPrefix("#EXT-X-BYTERANGE") }) {
            throw MacMediaDownloadError.unsupportedHLSByteRanges
        }
        if lines.contains(where: {
            $0.hasPrefix("#EXT-X-KEY")
                && $0.localizedCaseInsensitiveContains("METHOD=NONE") == false
        }) {
            throw MacMediaDownloadError.encryptedHLSUnsupported
        }

        var segmentURLs: [URL] = []
        var variants: [(bandwidth: Int, url: URL)] = []
        var initializationURL: URL?
        var pendingVariantBandwidth: Int?
        var expectsMediaSegment = false

        for line in lines {
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                pendingVariantBandwidth = hlsIntegerAttribute("BANDWIDTH", in: line) ?? 0
                continue
            }

            if line.hasPrefix("#EXT-X-MAP:"),
               let uri = hlsStringAttribute("URI", in: line),
               let url = URL(string: uri, relativeTo: manifestURL)?.absoluteURL {
                initializationURL = url
                continue
            }

            if line.hasPrefix("#EXTINF:") {
                expectsMediaSegment = true
                continue
            }

            guard line.hasPrefix("#") == false,
                  let url = URL(string: line, relativeTo: manifestURL)?.absoluteURL else {
                continue
            }

            if let bandwidth = pendingVariantBandwidth {
                variants.append((bandwidth, url))
                pendingVariantBandwidth = nil
            } else if expectsMediaSegment {
                segmentURLs.append(url)
                expectsMediaSegment = false
            }
        }

        let preferredVariantURL = variants.max { $0.bandwidth < $1.bandwidth }?.url
        return ParsedHLSManifest(
            preferredVariantURL: preferredVariantURL,
            initializationURL: initializationURL,
            segmentURLs: segmentURLs
        )
    }

    private static func hlsIntegerAttribute(_ name: String, in line: String) -> Int? {
        guard let value = hlsAttribute(name, in: line) else { return nil }
        return Int(value.trimmingCharacters(in: CharacterSet(charactersIn: "\"")))
    }

    private static func hlsStringAttribute(_ name: String, in line: String) -> String? {
        hlsAttribute(name, in: line)?.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
    }

    private static func hlsAttribute(_ name: String, in line: String) -> String? {
        let marker = "\(name)="
        guard let range = line.range(of: marker) else { return nil }
        let remainder = line[range.upperBound...]

        if remainder.hasPrefix("\"") {
            let content = remainder.dropFirst()
            guard let endQuote = content.firstIndex(of: "\"") else { return nil }
            return String(content[..<endQuote])
        }

        return String(remainder.prefix { $0 != "," })
    }

    private static func fetchData(from url: URL) async throws -> Data {
        let request = videoRequest(for: url)

        let (data, response) = try await RezkaURLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode),
              data.isEmpty == false else {
            throw MacMediaDownloadError.invalidResponse((response as? HTTPURLResponse)?.statusCode)
        }
        return data
    }

    static func convertTransportStreamToMP4(_ sourceURL: URL) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        guard try await asset.load(.isPlayable) else {
            throw MacMediaDownloadError.hlsConversionFailed
        }

        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetPassthrough
        ) else {
            throw MacMediaDownloadError.hlsConversionFailed
        }
        let cancellableExportSession = CancellableAssetExportSession(exportSession)

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("rezka-\(UUID().uuidString)")
            .appendingPathExtension("mp4")

        do {
            try await withTaskCancellationHandler {
                try await exportSession.export(to: outputURL, as: .mp4)
            } onCancel: {
                cancellableExportSession.value.cancelExport()
            }
            return outputURL
        } catch {
            MacDownloadFiles.removeTemporaryFile(outputURL)
            throw MacMediaDownloadError.hlsConversionFailed
        }
    }
}
#endif
