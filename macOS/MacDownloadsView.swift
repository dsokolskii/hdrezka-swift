#if os(macOS)
import SwiftUI

struct MacDownloadsView: View {
    @EnvironmentObject private var downloadCoordinator: MacMediaDownloadCoordinator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                pageHeader

                if downloadCoordinator.downloads.isEmpty {
                    emptyState
                } else {
                    downloadsContent
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 24)
            .padding(.bottom, 48)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Загрузки")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text(headerSubtitle)
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var headerSubtitle: String {
        if downloadCoordinator.activeDownloadCount > 0 {
            return "Активных загрузок: \(downloadCoordinator.activeDownloadCount)"
        }

        if recentDownloads.isEmpty == false {
            return "Все текущие загрузки завершены"
        }

        return "Здесь появятся фильмы и серии, которые вы скачиваете"
    }

    @ViewBuilder
    private var downloadsContent: some View {
        if activeDownloads.isEmpty == false {
            downloadSection(
                title: "Активные загрузки",
                count: activeDownloads.count,
                downloads: activeDownloads
            )
        }

        if recentDownloads.isEmpty == false {
            downloadSection(
                title: "Недавние",
                count: recentDownloads.count,
                downloads: recentDownloads,
                showsClearButton: true
            )
        }
    }

    private func downloadSection(
        title: String,
        count: Int,
        downloads: [MacMediaDownloadItem],
        showsClearButton: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)

                Text("\(count)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppTheme.pill, in: Capsule())

                Spacer(minLength: 16)

                if showsClearButton {
                    Button {
                        downloadCoordinator.removeFinishedDownloads()
                    } label: {
                        Label("Очистить список", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Удалить завершённые, отменённые и неудачные загрузки из списка")
                }
            }

            LazyVStack(spacing: 12) {
                ForEach(downloads) { item in
                    MacDownloadRow(
                        item: item,
                        onCancel: {
                            downloadCoordinator.cancel(id: item.id)
                        },
                        onReveal: {
                            downloadCoordinator.revealCompletedDownload(for: item.key)
                        }
                    )
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(AppTheme.accent)

            Text("Загрузок пока нет")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            Text("Начните загрузку на странице фильма или сериала — прогресс появится здесь.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(36)
        .frame(maxWidth: .infinity, minHeight: 230)
        .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(AppTheme.hairline.opacity(0.5), lineWidth: 1)
        }
    }

    private var activeDownloads: [MacMediaDownloadItem] {
        downloadCoordinator.downloads.filter(\.isActive)
    }

    private var recentDownloads: [MacMediaDownloadItem] {
        Array(downloadCoordinator.downloads.filter { $0.isActive == false }.reversed())
    }
}

private struct MacDownloadRow: View {
    let item: MacMediaDownloadItem
    let onCancel: () -> Void
    let onReveal: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            statusIcon

            VStack(alignment: .leading, spacing: 14) {
                rowHeader

                if item.isActive {
                    activeProgress
                    metricsGrid
                } else {
                    finishedDetails
                }

                if let failureMessage {
                    Label(failureMessage, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red.opacity(0.9))
                        .lineLimit(2)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(AppTheme.hairline.opacity(0.5), lineWidth: 1)
        }
    }

    private var statusIcon: some View {
        Image(systemName: statusPresentation.systemImage)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(statusPresentation.color)
            .frame(width: 36, height: 36)
            .background(statusPresentation.color.opacity(0.14), in: Circle())
    }

    private var rowHeader: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                HStack(spacing: 7) {
                    if item.subtitle.isEmpty == false {
                        Text(item.subtitle)
                            .lineLimit(1)
                    }

                    Text(item.key.quality.rawValue)
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AppTheme.pill, in: Capsule())
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            Label(statusPresentation.title, systemImage: statusPresentation.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusPresentation.color)
                .lineLimit(1)

            actionButton
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch item.state {
        case .queued, .preparing, .downloading:
            Button(role: .destructive, action: onCancel) {
                Label("Отменить", systemImage: "xmark.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Отменить загрузку")

        case .completed:
            Button(action: onReveal) {
                Label("Показать в Finder", systemImage: "folder")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

        case .failed, .cancelled:
            EmptyView()
        }
    }

    private var activeProgress: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let progress = normalizedProgress {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(AppTheme.accent)

                HStack {
                    Text(progressStageTitle)
                    Spacer(minLength: 12)
                    Text("\(Int(progress * 100))%")
                        .monospacedDigit()
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(AppTheme.accent)

                Text("\(progressStageTitle) • прогресс уточняется")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: metricColumns, alignment: .leading, spacing: 10) {
            metric(title: "Размер", value: totalSizeText)
            metric(title: "Скачано", value: byteCount(item.downloadedBytes))
            metric(title: "Осталось", value: remainingSizeText)
            metric(title: "Скорость", value: speedText)
            metric(title: "До конца", value: remainingTimeText)
        }
    }

    private var metricColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(minimum: 82), spacing: 18, alignment: .leading),
            count: 5
        )
    }

    private func metric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .tracking(0.7)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.callout.monospacedDigit().weight(.medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var finishedDetails: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc")
                .foregroundStyle(.secondary)

            Text(item.destinationURL.lastPathComponent)
                .lineLimit(1)
                .truncationMode(.middle)

            if item.downloadedBytes > 0 {
                Text("•")
                Text(byteCount(item.downloadedBytes))
                    .monospacedDigit()
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }

    private var statusPresentation: DownloadStatusPresentation {
        switch item.state {
        case .queued:
            DownloadStatusPresentation(
                title: "В очереди",
                systemImage: "clock",
                color: .orange
            )
        case .preparing:
            DownloadStatusPresentation(
                title: "Подготовка",
                systemImage: "arrow.trianglehead.2.clockwise.rotate.90",
                color: .orange
            )
        case .downloading:
            DownloadStatusPresentation(
                title: "Загружается",
                systemImage: "arrow.down.circle.fill",
                color: AppTheme.accent
            )
        case .completed:
            DownloadStatusPresentation(
                title: "Завершено",
                systemImage: "checkmark.circle.fill",
                color: .green
            )
        case .failed:
            DownloadStatusPresentation(
                title: "Ошибка",
                systemImage: "exclamationmark.triangle.fill",
                color: .red
            )
        case .cancelled:
            DownloadStatusPresentation(
                title: "Отменено",
                systemImage: "xmark.circle.fill",
                color: .secondary
            )
        }
    }

    private var progressStageTitle: String {
        switch item.state {
        case .queued:
            "Ожидает начала"
        case .preparing:
            "Получение ссылки"
        case .downloading:
            "Скачивание файла"
        case .completed:
            "Загрузка завершена"
        case .failed:
            "Не удалось загрузить"
        case .cancelled:
            "Загрузка отменена"
        }
    }

    private var failureMessage: String? {
        switch item.state {
        case .failed(let message):
            message
        case .queued, .preparing, .downloading, .completed, .cancelled:
            nil
        }
    }

    private var normalizedProgress: Double? {
        item.progress.map { min(1, max(0, $0)) }
    }

    private var totalSizeText: String {
        guard let totalBytes = item.totalBytes else { return "Уточняется" }
        let formattedSize = byteCount(totalBytes)
        return item.isTotalBytesEstimated ? "≈ \(formattedSize)" : formattedSize
    }

    private var remainingSizeText: String {
        guard let remainingBytes = item.remainingBytes else { return "Уточняется" }
        let formattedSize = byteCount(remainingBytes)
        return item.isTotalBytesEstimated ? "≈ \(formattedSize)" : formattedSize
    }

    private var speedText: String {
        guard let bytesPerSecond = item.bytesPerSecond, bytesPerSecond > 0 else { return "—" }
        return "\(byteCount(Int64(bytesPerSecond)))/с"
    }

    private var remainingTimeText: String {
        guard let estimatedTimeRemaining = item.estimatedTimeRemaining,
              estimatedTimeRemaining.isFinite,
              estimatedTimeRemaining >= 0 else {
            return "Уточняется"
        }
        return duration(estimatedTimeRemaining)
    }

    private func byteCount(_ bytes: Int64) -> String {
        ByteCountFormatter.string(
            fromByteCount: max(0, bytes),
            countStyle: .file
        )
    }

    private func duration(_ interval: TimeInterval) -> String {
        let totalSeconds = max(0, Int(interval.rounded(.up)))

        if totalSeconds < 60 {
            return "\(totalSeconds) сек"
        }

        let totalMinutes = totalSeconds / 60
        if totalMinutes < 60 {
            let seconds = totalSeconds % 60
            return seconds == 0
                ? "\(totalMinutes) мин"
                : "\(totalMinutes) мин \(seconds) сек"
        }

        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return minutes == 0
            ? "\(hours) ч"
            : "\(hours) ч \(minutes) мин"
    }
}

private struct DownloadStatusPresentation {
    let title: String
    let systemImage: String
    let color: Color
}
#endif
