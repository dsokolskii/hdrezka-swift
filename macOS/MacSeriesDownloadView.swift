#if os(macOS)
import SwiftUI

struct MacSeriesDownloadView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var coordinator: MacMediaDownloadCoordinator

    let context: MacSeriesDownloadContext

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()
                .overlay(AppTheme.hairline.opacity(0.45))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(context.seasons) { season in
                        seasonRow(season)
                    }
                }
                .padding(24)
            }
            .scrollIndicators(.automatic)
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 440, idealHeight: 620)
        .background(ScreenBackground())
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Скачать сериал")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text(context.title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)

                Text("\(context.translationTitle) • \(context.quality.rawValue)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 16)

            let activeDownloadCount = coordinator.activeDownloadCount(for: context.mediaID)
            if activeDownloadCount > 0 {
                Label(
                    "В очереди: \(activeDownloadCount)",
                    systemImage: "arrow.down.circle"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }

            Button("Готово") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    private func seasonRow(_ season: MacSeriesDownloadSeason) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(season.title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)

                Text(seasonSummary(season))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 12)

                Button {
                    downloadSeason(season)
                } label: {
                    Label(seasonButtonTitle(season), systemImage: "arrow.down.to.line")
                }
                .disabled(season.episodes.isEmpty || seasonHasActiveDownloads(season))
            }

            ScrollView(.horizontal) {
                LazyHStack(spacing: 10) {
                    ForEach(season.episodes) { episode in
                        episodeButton(episode, season: season)
                    }
                }
                .padding(.bottom, 4)
            }
            .scrollIndicators(.automatic)
        }
        .padding(16)
        .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(AppTheme.hairline.opacity(0.45), lineWidth: 1)
        }
    }

    private func episodeButton(_ episode: Episode, season: MacSeriesDownloadSeason) -> some View {
        let key = downloadKey(seasonID: season.id, episodeID: episode.id)
        let state = coordinator.state(for: key)

        return Button {
            if case .completed = state {
                coordinator.revealCompletedDownload(for: key)
            } else {
                downloadEpisode(episode, season: season)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Серия \(episode.id)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)

                    Spacer(minLength: 0)

                    episodeStatusIcon(state)
                }

                Text(episode.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                episodeProgress(state)
            }
            .padding(12)
            .frame(width: 132, height: 92, alignment: .topLeading)
            .background(episodeBackground(state), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(episodeBorder(state), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(state?.isActive == true)
        .help(episodeHelp(state))
    }

    @ViewBuilder
    private func episodeStatusIcon(_ state: MacMediaDownloadState?) -> some View {
        switch state {
        case .queued, .preparing:
            ProgressView()
                .controlSize(.mini)
        case .downloading:
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.blue)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        case .cancelled:
            Image(systemName: "xmark.circle")
                .foregroundStyle(.secondary)
        case nil:
            Image(systemName: "arrow.down.circle")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func episodeProgress(_ state: MacMediaDownloadState?) -> some View {
        switch state {
        case .downloading(let progress):
            if let progress {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
            }
        case .queued:
            Text("В очереди")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        case .preparing:
            Text("Получение ссылки")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        case .completed:
            Text("Показать в Finder")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.green)
        case .failed:
            Text("Повторить")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.red)
        case .cancelled:
            Text("Отменено")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        case nil:
            Text("Скачать")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func episodeBackground(_ state: MacMediaDownloadState?) -> Color {
        switch state {
        case .completed:
            .green.opacity(0.12)
        case .failed:
            .red.opacity(0.1)
        case .downloading, .preparing, .queued:
            .blue.opacity(0.11)
        case .cancelled, nil:
            .white.opacity(0.055)
        }
    }

    private func episodeBorder(_ state: MacMediaDownloadState?) -> Color {
        switch state {
        case .completed:
            .green.opacity(0.45)
        case .failed:
            .red.opacity(0.45)
        case .downloading, .preparing, .queued:
            .blue.opacity(0.42)
        case .cancelled, nil:
            AppTheme.hairline.opacity(0.4)
        }
    }

    private func episodeHelp(_ state: MacMediaDownloadState?) -> String {
        switch state {
        case .completed:
            "Показать скачанный файл в Finder"
        case .failed(let message):
            message
        case .queued:
            "Серия ожидает загрузки"
        case .preparing:
            "Получаем свежую ссылку на видео"
        case .downloading(let progress):
            progress.map { "Скачано \(Int($0 * 100))%" } ?? "Скачивание"
        case .cancelled:
            "Загрузка отменена. Нажмите, чтобы начать снова"
        case nil:
            "Выбрать папку и скачать эту серию"
        }
    }

    private func seasonSummary(_ season: MacSeriesDownloadSeason) -> String {
        let completed = season.episodes.filter { episode in
            if case .completed = coordinator.state(
                for: downloadKey(seasonID: season.id, episodeID: episode.id)
            ) {
                return true
            }
            return false
        }.count

        if completed > 0 {
            return "\(completed) из \(season.episodes.count) скачано"
        }
        return "\(season.episodes.count) серий"
    }

    private func seasonButtonTitle(_ season: MacSeriesDownloadSeason) -> String {
        let allCompleted = season.episodes.isEmpty == false && season.episodes.allSatisfy { episode in
            if case .completed = coordinator.state(
                for: downloadKey(seasonID: season.id, episodeID: episode.id)
            ) {
                return true
            }
            return false
        }
        return allCompleted ? "Скачать снова" : "Скачать сезон"
    }

    private func seasonHasActiveDownloads(_ season: MacSeriesDownloadSeason) -> Bool {
        season.episodes.contains { episode in
            coordinator.state(
                for: downloadKey(seasonID: season.id, episodeID: episode.id)
            )?.isActive == true
        }
    }

    private func downloadSeason(_ season: MacSeriesDownloadSeason) {
        Task {
            guard let directoryURL = await MacDownloadDestinationPicker.directory(
                prompt: "Куда сохранить \(season.title.lowercased())?"
            ) else { return }

            for episode in season.episodes {
                enqueue(episode: episode, season: season, directoryURL: directoryURL)
            }
        }
    }

    private func downloadEpisode(_ episode: Episode, season: MacSeriesDownloadSeason) {
        Task {
            guard let directoryURL = await MacDownloadDestinationPicker.directory(
                prompt: "Куда сохранить серию \(episode.id)?"
            ) else { return }
            enqueue(episode: episode, season: season, directoryURL: directoryURL)
        }
    }

    private func enqueue(episode: Episode, season: MacSeriesDownloadSeason, directoryURL: URL) {
        coordinator.enqueueEpisode(
            key: downloadKey(seasonID: season.id, episodeID: episode.id),
            directoryURL: directoryURL,
            proposedFilename: episodeFilename(episode: episode, season: season),
            title: context.title,
            subtitle: "\(season.title), серия \(episode.id): \(episode.title) • \(context.translationTitle)"
        )
    }

    private func downloadKey(seasonID: Int, episodeID: Int) -> MacMediaDownloadKey {
        MacMediaDownloadKey(
            mediaID: context.mediaID,
            translationID: context.translationID,
            seasonID: seasonID,
            episodeID: episodeID,
            quality: context.quality
        )
    }

    private func episodeFilename(episode: Episode, season: MacSeriesDownloadSeason) -> String {
        let seasonNumber = String(format: "%02d", season.id)
        let episodeNumber = String(format: "%02d", episode.id)
        return "\(context.title) - \(context.translationTitle) - S\(seasonNumber)E\(episodeNumber) - \(context.quality.rawValue).mp4"
    }
}
#endif
