#if os(macOS)
import AppKit
import Foundation

struct MacMediaDownloadKey: Hashable {
    let mediaID: Int
    let translationID: Int
    let seasonID: Int?
    let episodeID: Int?
    let quality: Media.Quality
}

enum MacMediaDownloadState: Equatable {
    case queued
    case preparing
    case downloading(Double?)
    case completed(URL)
    case failed(String)
    case cancelled

    var isActive: Bool {
        switch self {
        case .queued, .preparing, .downloading:
            true
        case .completed, .failed, .cancelled:
            false
        }
    }

    var progress: Double? {
        guard case .downloading(let progress) = self else { return nil }
        return progress
    }
}

struct MacMediaDownloadItem: Identifiable, Equatable {
    let id: UUID
    let key: MacMediaDownloadKey
    let title: String
    let subtitle: String
    let destinationURL: URL
    let enqueuedAt: Date
    var state: MacMediaDownloadState
    var downloadedBytes: Int64
    var totalBytes: Int64?
    var isTotalBytesEstimated: Bool
    var bytesPerSecond: Double?
    var estimatedTimeRemaining: TimeInterval?

    var isActive: Bool {
        state.isActive
    }

    var progress: Double? {
        if let stateProgress = state.progress {
            return stateProgress
        }

        guard let totalBytes, totalBytes > 0 else { return nil }
        return min(1, Double(downloadedBytes) / Double(totalBytes))
    }

    var remainingBytes: Int64? {
        guard let totalBytes else { return nil }
        return max(0, totalBytes - downloadedBytes)
    }
}

struct MacSeriesDownloadSeason: Identifiable {
    let id: Int
    let title: String
    let episodes: [Episode]
}

struct MacSeriesDownloadContext {
    let mediaID: Int
    let title: String
    let translationID: Int
    let translationTitle: String
    let quality: Media.Quality
    let seasons: [MacSeriesDownloadSeason]
}

@MainActor
final class MacMediaDownloadCoordinator: ObservableObject {
    private struct Request {
        let id: UUID
        let key: MacMediaDownloadKey
        let title: String
        let subtitle: String
        let destinationURL: URL
        let securityScopedURL: URL
        let replacesExistingFile: Bool
        var hasSecurityScopedAccess = false
        var remoteURLs: [URL] = []
        var remoteURLIndex = 0
        var lastProgressDate = Date()
        var lastProgressBytes: Int64 = 0
        var smoothedBytesPerSecond: Double?
    }

    @Published private(set) var states: [MacMediaDownloadKey: MacMediaDownloadState] = [:]
    @Published private(set) var downloads: [MacMediaDownloadItem] = []

    private let api = MediaRezkaApi()
    private let maximumConcurrentDownloads = 2
    private var pendingRequests: [Request] = []
    private var activeRequests: [UUID: Request] = [:]
    private var preparationTasks: [UUID: Task<Void, Never>] = [:]
    private var downloadTasks: [UUID: URLSessionDownloadTask] = [:]
    private var hlsTasks: [UUID: Task<Void, Never>] = [:]
    private var progressObservations: [UUID: NSKeyValueObservation] = [:]
    private var reservedDestinationPaths: Set<String> = []

    var activeDownloadCount: Int {
        states.values.filter(\.isActive).count
    }

    func activeDownloadCount(for mediaID: Int) -> Int {
        states.reduce(into: 0) { count, item in
            if item.key.mediaID == mediaID, item.value.isActive {
                count += 1
            }
        }
    }

    func state(for key: MacMediaDownloadKey) -> MacMediaDownloadState? {
        states[key]
    }

    func enqueueMovie(
        key: MacMediaDownloadKey,
        destinationURL: URL,
        title: String,
        subtitle: String
    ) {
        enqueue(
            key: key,
            title: title,
            subtitle: subtitle,
            destinationURL: destinationURL,
            securityScopedURL: destinationURL,
            replacesExistingFile: true
        )
    }

    func enqueueEpisode(
        key: MacMediaDownloadKey,
        directoryURL: URL,
        proposedFilename: String,
        title: String,
        subtitle: String
    ) {
        guard states[key]?.isActive != true else { return }

        let destinationURL = MacDownloadFiles.uniqueDestinationURL(
            in: directoryURL,
            proposedFilename: proposedFilename,
            reservedPaths: &reservedDestinationPaths
        )
        enqueue(
            key: key,
            title: title,
            subtitle: subtitle,
            destinationURL: destinationURL,
            securityScopedURL: directoryURL,
            replacesExistingFile: false
        )
    }

    func revealCompletedDownload(for key: MacMediaDownloadKey) {
        guard case .completed(let url) = states[key] else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func cancel(id: UUID) {
        if let requestIndex = pendingRequests.firstIndex(where: { $0.id == id }) {
            let request = pendingRequests.remove(at: requestIndex)
            releaseResources(for: request)
            updateState(.cancelled, for: request)
            return
        }

        guard let request = activeRequests.removeValue(forKey: id) else { return }

        preparationTasks.removeValue(forKey: id)?.cancel()
        progressObservations.removeValue(forKey: id)?.invalidate()
        downloadTasks.removeValue(forKey: id)?.cancel()
        hlsTasks.removeValue(forKey: id)?.cancel()
        releaseResources(for: request)
        updateState(.cancelled, for: request)
        startPendingRequestsIfPossible()
    }

    func removeFinishedDownloads() {
        let finishedKeys = Set(downloads.filter { $0.isActive == false }.map(\.key))
        downloads.removeAll { $0.isActive == false }
        states = states.filter { finishedKeys.contains($0.key) == false }
    }

    private func enqueue(
        key: MacMediaDownloadKey,
        title: String,
        subtitle: String,
        destinationURL: URL,
        securityScopedURL: URL,
        replacesExistingFile: Bool
    ) {
        guard states[key]?.isActive != true else { return }

        var request = Request(
            id: UUID(),
            key: key,
            title: title,
            subtitle: subtitle,
            destinationURL: destinationURL,
            securityScopedURL: securityScopedURL,
            replacesExistingFile: replacesExistingFile
        )
        request.hasSecurityScopedAccess = securityScopedURL.startAccessingSecurityScopedResource()

        downloads.removeAll { $0.key == key }
        downloads.append(
            MacMediaDownloadItem(
                id: request.id,
                key: key,
                title: title,
                subtitle: subtitle,
                destinationURL: destinationURL,
                enqueuedAt: Date(),
                state: .queued,
                downloadedBytes: 0,
                totalBytes: nil,
                isTotalBytesEstimated: false,
                bytesPerSecond: nil,
                estimatedTimeRemaining: nil
            )
        )
        states[key] = .queued
        pendingRequests.append(request)
        startPendingRequestsIfPossible()
    }

    private func startPendingRequestsIfPossible() {
        while activeRequests.count < maximumConcurrentDownloads,
              pendingRequests.isEmpty == false {
            var request = pendingRequests.removeFirst()
            activeRequests[request.id] = request
            updateState(.preparing, for: request)

            let preparationTask = Task { [weak self] in
                guard let self else { return }

                do {
                    let streams = try await api.stream(
                        mediaId: request.key.mediaID,
                        translationId: request.key.translationID,
                        season: request.key.seasonID,
                        episode: request.key.episodeID
                    )
                    guard Task.isCancelled == false,
                          activeRequests[request.id] != nil else { return }

                    let remoteURLs = streams.streams(request.key.quality).compactMap(URL.init(string:))
                    guard remoteURLs.isEmpty == false else {
                        throw MacMediaDownloadError.qualityUnavailable(request.key.quality)
                    }

                    request.remoteURLs = remoteURLs
                    activeRequests[request.id] = request
                    preparationTasks.removeValue(forKey: request.id)
                    startDownloadAttempt(for: request)
                } catch {
                    guard Task.isCancelled == false,
                          activeRequests[request.id] != nil else { return }
                    preparationTasks.removeValue(forKey: request.id)
                    finish(request: request, result: .failure(error))
                }
            }
            preparationTasks[request.id] = preparationTask
        }
    }

    private func startDownloadAttempt(for originalRequest: Request) {
        var request = originalRequest
        guard request.remoteURLs.indices.contains(request.remoteURLIndex) else {
            finish(request: request, result: .failure(MacMediaDownloadError.allSourcesUnavailable))
            return
        }

        request.lastProgressDate = Date()
        request.lastProgressBytes = 0
        request.smoothedBytesPerSecond = nil
        activeRequests[request.id] = request
        resetProgress(for: request)

        let remoteURL = request.remoteURLs[request.remoteURLIndex]
        let urlRequest = MacHLSDownloader.videoRequest(for: remoteURL)

        updateState(.downloading(nil), for: request)

        let task = RezkaURLSession.shared.downloadTask(with: urlRequest) { [weak self] temporaryURL, response, error in
            guard let self else { return }

            if let error {
                Task { @MainActor in
                    self.handleAttemptFailure(for: request.id, error: error)
                }
                return
            }

            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode),
                  let temporaryURL else {
                let statusCode = (response as? HTTPURLResponse)?.statusCode
                Task { @MainActor in
                    self.handleAttemptFailure(
                        for: request.id,
                        error: MacMediaDownloadError.invalidResponse(statusCode)
                    )
                }
                return
            }

            do {
                let stagedURL = try MacDownloadFiles.stageDownloadedFile(temporaryURL)
                Task { @MainActor in
                    self.handleDownloadedFile(
                        at: stagedURL,
                        response: httpResponse,
                        requestID: request.id
                    )
                }
            } catch {
                Task { @MainActor in
                    self.handleAttemptFailure(for: request.id, error: error)
                }
            }
        }

        if MacHLSDownloader.looksLikeHLSURL(remoteURL) == false {
            progressObservations[request.id] = task.progress.observe(
                \.completedUnitCount,
                options: [.initial, .new]
            ) { [weak self] progress, _ in
                let downloadedBytes = max(0, progress.completedUnitCount)
                let totalBytes = progress.totalUnitCount > 0 ? progress.totalUnitCount : nil
                let fraction = totalBytes.map {
                    min(1, Double(downloadedBytes) / Double($0))
                }
                Task { @MainActor in
                    self?.recordProgress(
                        requestID: request.id,
                        downloadedBytes: downloadedBytes,
                        totalBytes: totalBytes,
                        fractionCompleted: fraction,
                        isTotalBytesEstimated: false
                    )
                }
            }
        }

        downloadTasks[request.id] = task
        task.resume()
    }

    private func handleAttemptFailure(for requestID: UUID, error: Error) {
        guard var request = activeRequests[requestID] else { return }

        progressObservations.removeValue(forKey: requestID)?.invalidate()
        downloadTasks.removeValue(forKey: requestID)
        hlsTasks.removeValue(forKey: requestID)
        request.remoteURLIndex += 1
        activeRequests[requestID] = request

        if request.remoteURLs.indices.contains(request.remoteURLIndex) {
            startDownloadAttempt(for: request)
        } else {
            finish(request: request, result: .failure(error))
        }
    }

    private func handleDownloadedFile(
        at temporaryURL: URL,
        response: HTTPURLResponse,
        requestID: UUID
    ) {
        guard let request = activeRequests[requestID] else {
            MacDownloadFiles.removeTemporaryFile(temporaryURL)
            return
        }

        do {
            if let manifestData = try MacHLSDownloader.hlsManifestData(
                at: temporaryURL,
                response: response,
                sourceURL: request.remoteURLs[request.remoteURLIndex]
            ) {
                MacDownloadFiles.removeTemporaryFile(temporaryURL)
                progressObservations.removeValue(forKey: request.id)?.invalidate()
                downloadTasks.removeValue(forKey: request.id)
                resetProgress(for: request)
                updateState(.downloading(0), for: request)
                processHLSManifest(manifestData, for: request)
                return
            }

            guard MacDownloadFiles.looksLikeErrorDocument(at: temporaryURL, response: response) == false else {
                throw MacMediaDownloadError.invalidVideoDocument
            }

            let fileSize = MacDownloadFiles.fileSize(at: temporaryURL)
            recordProgress(
                requestID: request.id,
                downloadedBytes: fileSize,
                totalBytes: fileSize,
                fractionCompleted: 1,
                isTotalBytesEstimated: false
            )

            try MacDownloadFiles.moveDownloadedFile(
                from: temporaryURL,
                to: request.destinationURL,
                replacingExistingFile: request.replacesExistingFile
            )
            finish(request: request, result: .success(request.destinationURL))
        } catch {
            MacDownloadFiles.removeTemporaryFile(temporaryURL)
            handleAttemptFailure(for: request.id, error: error)
        }
    }

    private func processHLSManifest(_ manifestData: Data, for request: Request) {
        let manifestURL = request.remoteURLs[request.remoteURLIndex]

        let hlsTask = Task { [weak self] in
            guard let self else { return }

            var transportStreamURL: URL?
            var convertedVideoURL: URL?

            do {
                transportStreamURL = try await MacHLSDownloader.download(
                    manifestData: manifestData,
                    manifestURL: manifestURL
                ) { [weak self] progress in
                    Task { @MainActor in
                        self?.recordProgress(
                            requestID: request.id,
                            downloadedBytes: progress.downloadedBytes,
                            totalBytes: progress.estimatedTotalBytes,
                            fractionCompleted: progress.fractionCompleted * 0.96,
                            isTotalBytesEstimated: progress.isTotalBytesEstimated
                        )
                    }
                }

                try Task.checkCancellation()
                guard let transportStreamURL else {
                    throw MacMediaDownloadError.hlsConversionFailed
                }

                updateState(.downloading(0.98), for: request)
                clearTransferRate(for: request)
                convertedVideoURL = try await MacHLSDownloader.convertTransportStreamToMP4(transportStreamURL)

                try Task.checkCancellation()
                guard let convertedVideoURL else {
                    throw MacMediaDownloadError.hlsConversionFailed
                }

                let finalFileSize = MacDownloadFiles.fileSize(at: convertedVideoURL)
                recordProgress(
                    requestID: request.id,
                    downloadedBytes: finalFileSize,
                    totalBytes: finalFileSize,
                    fractionCompleted: 1,
                    isTotalBytesEstimated: false
                )

                try MacDownloadFiles.moveDownloadedFile(
                    from: convertedVideoURL,
                    to: request.destinationURL,
                    replacingExistingFile: request.replacesExistingFile
                )
                MacDownloadFiles.removeTemporaryFile(transportStreamURL)
                finish(request: request, result: .success(request.destinationURL))
            } catch {
                if let transportStreamURL {
                    MacDownloadFiles.removeTemporaryFile(transportStreamURL)
                }
                if let convertedVideoURL {
                    MacDownloadFiles.removeTemporaryFile(convertedVideoURL)
                }
                if Task.isCancelled == false {
                    handleAttemptFailure(for: request.id, error: error)
                }
            }
        }
        hlsTasks[request.id] = hlsTask
    }

    private func updateState(_ state: MacMediaDownloadState, for request: Request) {
        states[request.key] = state

        guard let index = downloads.firstIndex(where: { $0.id == request.id }) else { return }
        downloads[index].state = state

        if state.isActive == false {
            downloads[index].bytesPerSecond = nil
            downloads[index].estimatedTimeRemaining = nil
        }
    }

    private func resetProgress(for request: Request) {
        guard let index = downloads.firstIndex(where: { $0.id == request.id }) else { return }
        downloads[index].downloadedBytes = 0
        downloads[index].totalBytes = nil
        downloads[index].isTotalBytesEstimated = false
        downloads[index].bytesPerSecond = nil
        downloads[index].estimatedTimeRemaining = nil
    }

    private func clearTransferRate(for request: Request) {
        guard var activeRequest = activeRequests[request.id] else { return }
        activeRequest.lastProgressDate = Date()
        activeRequest.lastProgressBytes = downloads.first(where: { $0.id == request.id })?.downloadedBytes ?? 0
        activeRequest.smoothedBytesPerSecond = nil
        activeRequests[request.id] = activeRequest

        guard let index = downloads.firstIndex(where: { $0.id == request.id }) else { return }
        downloads[index].bytesPerSecond = nil
        downloads[index].estimatedTimeRemaining = nil
    }

    private func recordProgress(
        requestID: UUID,
        downloadedBytes: Int64,
        totalBytes: Int64?,
        fractionCompleted: Double?,
        isTotalBytesEstimated: Bool
    ) {
        guard var request = activeRequests[requestID],
              let downloadIndex = downloads.firstIndex(where: { $0.id == requestID }) else { return }

        let normalizedDownloadedBytes = max(0, downloadedBytes)
        let normalizedTotalBytes = totalBytes.map { max(normalizedDownloadedBytes, $0) }
        let now = Date()
        let elapsed = now.timeIntervalSince(request.lastProgressDate)
        let byteDelta = normalizedDownloadedBytes - request.lastProgressBytes

        if elapsed >= 0.35, byteDelta >= 0 {
            let currentBytesPerSecond = Double(byteDelta) / elapsed
            if currentBytesPerSecond > 0 {
                if let previousSpeed = request.smoothedBytesPerSecond {
                    request.smoothedBytesPerSecond = previousSpeed * 0.72 + currentBytesPerSecond * 0.28
                } else {
                    request.smoothedBytesPerSecond = currentBytesPerSecond
                }
            }
            request.lastProgressDate = now
            request.lastProgressBytes = normalizedDownloadedBytes
        }

        activeRequests[requestID] = request

        let progress = fractionCompleted.map { min(1, max(0, $0)) }
        downloads[downloadIndex].state = .downloading(progress)
        downloads[downloadIndex].downloadedBytes = normalizedDownloadedBytes
        downloads[downloadIndex].totalBytes = normalizedTotalBytes
        downloads[downloadIndex].isTotalBytesEstimated = isTotalBytesEstimated
        downloads[downloadIndex].bytesPerSecond = request.smoothedBytesPerSecond

        if let totalBytes = normalizedTotalBytes,
           let bytesPerSecond = request.smoothedBytesPerSecond,
           bytesPerSecond > 0,
           totalBytes > normalizedDownloadedBytes {
            downloads[downloadIndex].estimatedTimeRemaining =
                Double(totalBytes - normalizedDownloadedBytes) / bytesPerSecond
        } else {
            downloads[downloadIndex].estimatedTimeRemaining = nil
        }
        states[request.key] = .downloading(progress)
    }

    private func releaseResources(for request: Request) {
        reservedDestinationPaths.remove(request.destinationURL.path)
        if request.hasSecurityScopedAccess {
            request.securityScopedURL.stopAccessingSecurityScopedResource()
        }
    }

    private func finish(request: Request, result: Result<URL, Error>) {
        preparationTasks.removeValue(forKey: request.id)?.cancel()
        progressObservations.removeValue(forKey: request.id)?.invalidate()
        downloadTasks.removeValue(forKey: request.id)
        hlsTasks.removeValue(forKey: request.id)
        activeRequests.removeValue(forKey: request.id)
        releaseResources(for: request)

        switch result {
        case .success(let destinationURL):
            updateState(.completed(destinationURL), for: request)
        case .failure(let error):
            updateState(.failed(error.localizedDescription), for: request)
        }

        startPendingRequestsIfPossible()
    }
}

enum MacMediaDownloadError: LocalizedError {
    case qualityUnavailable(Media.Quality)
    case allSourcesUnavailable
    case invalidResponse(Int?)
    case invalidVideoDocument
    case invalidHLSManifest
    case emptyHLSManifest
    case encryptedHLSUnsupported
    case unsupportedHLSByteRanges
    case cannotCreateTemporaryFile
    case hlsConversionFailed

    var errorDescription: String? {
        switch self {
        case .qualityUnavailable(let quality):
            "Качество \(quality.rawValue) недоступно для этой серии."
        case .allSourcesUnavailable:
            "Не удалось подключиться ни к одному источнику видео."
        case .invalidResponse(let statusCode):
            if let statusCode {
                "Сервер видео вернул ошибку \(statusCode)."
            } else {
                "Сервер видео вернул некорректный ответ."
            }
        case .invalidVideoDocument:
            "Вместо видео сервер вернул текстовую страницу."
        case .invalidHLSManifest:
            "Сервер вернул повреждённый HLS-плейлист."
        case .emptyHLSManifest:
            "В HLS-плейлисте отсутствуют видеофрагменты."
        case .encryptedHLSUnsupported:
            "Этот HLS-поток использует неподдерживаемое шифрование."
        case .unsupportedHLSByteRanges:
            "Этот вариант HLS-потока использует неподдерживаемые диапазоны байтов."
        case .cannotCreateTemporaryFile:
            "Не удалось создать временный файл для сборки видео."
        case .hlsConversionFailed:
            "Не удалось собрать MP4 из загруженных HLS-фрагментов."
        }
    }
}
#endif
