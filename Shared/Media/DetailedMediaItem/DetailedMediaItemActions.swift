import Foundation

enum PlaybackStartAction: Equatable {
    case play
    case resume
}

/// Действия и тексты страницы тайтла, общие для tvOS и macOS.
extension DetailedMediaItemViewModel {
    var displayTitle: String {
        title.isEmpty ? media.title : title
    }

    var displaySubtitle: String {
        if originalTitle.isEmpty == false {
            return originalTitle
        }

        return media.descriptionShort.isEmpty
            ? "Выберите озвучку, сезон, эпизод и качество перед запуском."
            : media.descriptionShort
    }

    func selectTranslation(id: Int) async {
        do {
            try await setCurrentTranslation(id: id)
        } catch {
            presentPlaybackError(error)
        }
    }

    func selectSeason(id: Int) async {
        do {
            try await setCurrentSeason(id: id)
        } catch {
            presentPlaybackError(error)
        }
    }

    func selectEpisode(id: Int) async {
        do {
            try await setCurrentEpisode(id: id)
        } catch {
            presentPlaybackError(error)
        }
    }

    /// Готовит поток и возвращает позицию старта; `nil` — запускать нечего.
    func startPlayback(_ action: PlaybackStartAction) async -> Double? {
        preparingPlaybackAction = action
        defer { preparingPlaybackAction = nil }

        guard await preparePlayback() else { return nil }

        switch action {
        case .play:
            clearPlaybackProgress()
            return 0
        case .resume:
            return resumePlaybackPosition ?? 0
        }
    }

    /// Автозапуск при открытии из «Продолжить просмотр»; срабатывает один раз.
    func autoResumePlayback(from requestedPosition: Double?) async -> Double? {
        guard didAttemptAutoPlayback == false,
              let requestedPosition, requestedPosition >= 0,
              phase.value != nil else { return nil }

        didAttemptAutoPlayback = true

        guard await preparePlayback() else { return nil }
        return requestedPosition > 0 ? requestedPosition : resumePlaybackPosition ?? 0
    }
}
