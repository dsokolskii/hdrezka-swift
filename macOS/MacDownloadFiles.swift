#if os(macOS)
import AppKit
import Foundation
import UniformTypeIdentifiers

/// File-system side of downloads: staging, naming, validation and moving.
enum MacDownloadFiles {
    static func moveDownloadedFile(
        from temporaryURL: URL,
        to destinationURL: URL,
        replacingExistingFile: Bool
    ) throws {
        let fileManager = FileManager.default
        let parentDirectory = destinationURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true)

        if replacingExistingFile, fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: temporaryURL)
        } else {
            try fileManager.moveItem(at: temporaryURL, to: destinationURL)
        }
    }

    static func stageDownloadedFile(_ sourceURL: URL) throws -> URL {
        let stagedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("rezka-\(UUID().uuidString)")
            .appendingPathExtension("download")
        try FileManager.default.moveItem(at: sourceURL, to: stagedURL)
        return stagedURL
    }

    static func fileSize(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(max(0, values?.fileSize ?? 0))
    }

    static func looksLikeErrorDocument(
        at fileURL: URL,
        response: HTTPURLResponse
    ) -> Bool {
        let mimeType = response.mimeType?.lowercased() ?? ""
        if mimeType.contains("text/html") || mimeType.contains("application/json") {
            return true
        }

        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return false }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: 64)) ?? Data()
        let prefix = String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return prefix.hasPrefix("<!doctype html")
            || prefix.hasPrefix("<html")
            || prefix.hasPrefix("{")
    }

    static func removeTemporaryFile(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func uniqueDestinationURL(
        in directoryURL: URL,
        proposedFilename: String,
        reservedPaths: inout Set<String>
    ) -> URL {
        let filename = safeFilename(proposedFilename)
        let candidate = directoryURL.appendingPathComponent(filename)
        let fileManager = FileManager.default

        guard fileManager.fileExists(atPath: candidate.path)
                || reservedPaths.contains(candidate.path) else {
            reservedPaths.insert(candidate.path)
            return candidate
        }

        let fileExtension = candidate.pathExtension
        let basename = candidate.deletingPathExtension().lastPathComponent
        var suffix = 2

        while true {
            let suffixedName = fileExtension.isEmpty
                ? "\(basename) (\(suffix))"
                : "\(basename) (\(suffix)).\(fileExtension)"
            let suffixedURL = directoryURL.appendingPathComponent(suffixedName)
            if fileManager.fileExists(atPath: suffixedURL.path) == false,
               reservedPaths.contains(suffixedURL.path) == false {
                reservedPaths.insert(suffixedURL.path)
                return suffixedURL
            }
            suffix += 1
        }
    }

    static func safeFilename(_ value: String) -> String {
        let forbiddenCharacters = CharacterSet(charactersIn: "/\\:?%*|\"<>")
            .union(.controlCharacters)
        let sanitized = value.components(separatedBy: forbiddenCharacters).joined(separator: "-")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let fallback = sanitized.isEmpty ? "Видео.mp4" : sanitized
        guard fallback.count > 180 else { return fallback }

        let url = URL(fileURLWithPath: fallback)
        let fileExtension = url.pathExtension
        let basename = url.deletingPathExtension().lastPathComponent
        let shortenedBasename = String(basename.prefix(max(1, 179 - fileExtension.count)))
        return fileExtension.isEmpty ? shortenedBasename : "\(shortenedBasename).\(fileExtension)"
    }
}

@MainActor
enum MacDownloadDestinationPicker {
    static func videoFile(suggestedFilename: String) async -> URL? {
        let panel = NSSavePanel()
        panel.title = "Сохранить видео"
        panel.prompt = "Скачать"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = MacDownloadFiles.safeFilename(suggestedFilename)

        return await withCheckedContinuation { continuation in
            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
        }
    }

    static func directory(prompt: String) async -> URL? {
        let panel = NSOpenPanel()
        panel.title = prompt
        panel.prompt = "Выбрать"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        return await withCheckedContinuation { continuation in
            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
        }
    }
}
#endif
