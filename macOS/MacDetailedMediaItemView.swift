#if os(macOS)
import SwiftUI

/// Нативная страница тайтла для macOS с той же структурой, что и tvOS:
/// постер и управление слева, факты о тайтле справа, основное описание ниже.
struct MacDetailedMediaItemView: View {
    @EnvironmentObject private var playbackCoordinator: MacPlaybackCoordinator
    @EnvironmentObject private var downloadCoordinator: MacMediaDownloadCoordinator

    @StateObject private var viewModel: DetailedMediaItemViewModel
    @StateObject private var bookmarkViewModel: MediaBookmarksViewModel

    @State private var playerStartTime: Double = 0
    @State private var isSeriesDownloadPresented = false

    private let autoResumePlaybackPosition: Double?

    init(
        viewModel: DetailedMediaItemViewModel,
        bookmarkViewModel: MediaBookmarksViewModel,
        autoResumePlaybackPosition: Double? = nil
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        _bookmarkViewModel = StateObject(wrappedValue: bookmarkViewModel)
        self.autoResumePlaybackPosition = autoResumePlaybackPosition
    }

    var body: some View {
        ZStack {
            ScreenBackground()

            detailScroll
        }
        .navigationDestination(for: Media.self) { media in
            MacDetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel
            )
        }
        .detailedMediaItemAlerts(viewModel: viewModel, bookmarkViewModel: bookmarkViewModel, retry: refreshTask)
        .sheet(isPresented: $isSeriesDownloadPresented) {
            if let context = seriesDownloadContext {
                MacSeriesDownloadView(
                    coordinator: downloadCoordinator,
                    context: context
                )
            }
        }
        .task {
            refreshTask()
        }
    }

    private var detailScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                heroRow
                descriptionContent

                relatedTitlesSection
                episodeScheduleSection
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 24)
            .padding(.bottom, 56)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Main content row

    private var heroRow: some View {
        HStack(alignment: .top, spacing: 28) {
            leftColumn

            VStack(alignment: .leading, spacing: 18) {
                titleHeader
                factsPanel
            }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            posterView
            heroControlsPanel
        }
        .frame(width: 220, alignment: .topLeading)
    }

    private var posterView: some View {
        let posterShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        return Group {
            if let coverUrl = viewModel.coverUrl {
                CacheAsyncImage(
                    url: coverUrl,
                    targetSize: CGSize(width: 440, height: 660),
                    session: RezkaURLSession.shared,
                    requestHeaders: ApiConstants.imageHeaders
                ) { phase in
                    phase.view
                }
            } else {
                ZStack {
                    posterShape.fill(.quaternary)
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.36))
                }
            }
        }
        .frame(width: 220, height: 330)
        .clipShape(posterShape)
    }

    private var heroControlsPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Menu {
                    BookmarkFolderMenuItems(viewModel: viewModel, bookmarkViewModel: bookmarkViewModel)
                } label: {
                    Image(systemName: bookmarkViewModel.bookMarkIcon(for: viewModel.media))
                        .foregroundStyle(bookmarkViewModel.isBookmarked(for: viewModel.media) ? .yellow : .white)
                        .frame(width: 22)
                }
                .disabled(viewModel.mediaID == nil || bookmarkViewModel.isUpdating || bookmarkViewModel.folders.isEmpty)
                .task {
                    if bookmarkViewModel.folders.isEmpty {
                        await bookmarkViewModel.load()
                    }
                    await bookmarkViewModel.refreshContainingFolders(for: viewModel.media)
                }

                Button {
                    startPlayback(.play)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text("Смотреть")
                    }
                    .frame(maxWidth: .infinity)
                }
                .appButton(.primary)
                .disabled(viewModel.isPreparingPlayback)
                .overlay {
                    if viewModel.preparingPlaybackAction == .play {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }

            if viewModel.resumePlaybackPosition != nil {
                Button {
                    startPlayback(.resume)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "forward.fill")
                        Text(viewModel.resumePlaybackCompactTitle)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(viewModel.isPreparingPlayback)
                .overlay {
                    if viewModel.preparingPlaybackAction == .resume {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }

            if let title = viewModel.currentTranslationTitle {
                translationMenu(title: title)
            }

            if let seasons = viewModel.seasonsInCurrentTranslation, seasons.isEmpty == false {
                HStack(spacing: 8) {
                    seasonMenu
                    episodeMenu
                }
            }

            if viewModel.streams?.qualities != nil {
                qualityMenu
            }

            downloadButton

            if let message = movieDownloadErrorMessage {
                Text(message)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.red.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .menuStyle(.button)
        .appButton()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(viewModel.media.isSeries ? "Сериал" : "Фильм")
                .font(.caption.weight(.bold))
                .tracking(1.4)
                .foregroundStyle(.secondary)

            Text(viewModel.displayTitle)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(3)

            if viewModel.displaySubtitle.isEmpty == false {
                Text(viewModel.displaySubtitle)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var descriptionContent: some View {
        if viewModel.description.isEmpty == false {
            ExpandableText(text: viewModel.description, collapsedLineLimit: 4)
        }
    }

    // MARK: - Playback selectors

    @ViewBuilder
    private func translationMenu(title: String) -> some View {
        Menu {
            TranslationMenuItems(viewModel: viewModel)
        } label: {
            selectorLabel(title, systemImage: "quote.bubble")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var qualityMenu: some View {
        Menu {
            QualityMenuItems(viewModel: viewModel)
        } label: {
            selectorLabel(viewModel.historyMedia.quality.rawValue, systemImage: "slider.horizontal.3")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var seasonMenu: some View {
        Menu {
            SeasonMenuItems(viewModel: viewModel)
        } label: {
            selectorLabel(viewModel.currentSeasonTitle, systemImage: "square.stack.3d.up")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var episodeMenu: some View {
        Menu {
            EpisodeMenuItems(viewModel: viewModel)
        } label: {
            selectorLabel(viewModel.currentEpisodeTitle, systemImage: "rectangle.stack")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var downloadButton: some View {
        Button(action: handleDownloadButton) {
            HStack(spacing: 7) {
                Image(systemName: downloadButtonSystemImage)
                Text(downloadButtonTitle)
                    .lineLimit(1)
                Spacer(minLength: 0)

                if case .downloading(let progress)? = movieDownloadState,
                   let progress {
                    Text("\(Int(progress * 100))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                } else if viewModel.media.isSeries,
                          let mediaID = viewModel.mediaID,
                          downloadCoordinator.activeDownloadCount(for: mediaID) > 0 {
                    Text("\(downloadCoordinator.activeDownloadCount(for: mediaID))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(canDownload == false || movieDownloadState?.isActive == true)
    }

    private func selectorLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var canDownload: Bool {
        viewModel.mediaID != nil
            && viewModel.currentTranslationTitle != nil
            && viewModel.historyMedia.quality != .unknown
            && viewModel.streams?.qualities?.contains(viewModel.historyMedia.quality) == true
    }

    private var movieDownloadKey: MacMediaDownloadKey? {
        guard viewModel.media.isSeries == false,
              let mediaID = viewModel.mediaID else { return nil }

        return MacMediaDownloadKey(
            mediaID: mediaID,
            translationID: viewModel.historyMedia.translation,
            seasonID: nil,
            episodeID: nil,
            quality: viewModel.historyMedia.quality
        )
    }

    private var movieDownloadState: MacMediaDownloadState? {
        guard let movieDownloadKey else { return nil }
        return downloadCoordinator.state(for: movieDownloadKey)
    }

    private var movieDownloadErrorMessage: String? {
        guard case .failed(let message)? = movieDownloadState else { return nil }
        return message
    }

    private var downloadButtonTitle: String {
        if viewModel.media.isSeries {
            return "Загрузить"
        }

        switch movieDownloadState {
        case .queued:
            return "В очереди"
        case .preparing:
            return "Получение ссылки"
        case .downloading:
            return "Загрузка"
        case .completed:
            return "Показать в Finder"
        case .failed:
            return "Повторить загрузку"
        case .cancelled:
            return "Загрузить снова"
        case nil:
            return "Загрузить"
        }
    }

    private var downloadButtonSystemImage: String {
        switch movieDownloadState {
        case .completed:
            return "folder"
        case .failed:
            return "arrow.clockwise"
        case .cancelled:
            return "arrow.down.to.line"
        case .queued, .preparing, .downloading:
            return "arrow.down.circle.fill"
        case nil:
            return "arrow.down.to.line"
        }
    }

    private var seriesDownloadContext: MacSeriesDownloadContext? {
        guard viewModel.media.isSeries,
              let mediaID = viewModel.mediaID,
              let translationTitle = viewModel.currentTranslationTitle,
              let seasonTitles = viewModel.seasonsInCurrentTranslation else { return nil }

        let seasons = seasonTitles.map { seasonID, seasonTitle in
            MacSeriesDownloadSeason(
                id: seasonID,
                title: seasonTitle,
                episodes: viewModel.season?.episodes[seasonID] ?? []
            )
        }

        return MacSeriesDownloadContext(
            mediaID: mediaID,
            title: viewModel.displayTitle,
            translationID: viewModel.historyMedia.translation,
            translationTitle: translationTitle,
            quality: viewModel.historyMedia.quality,
            seasons: seasons
        )
    }

    // MARK: - Facts panel

    @ViewBuilder
    private var factsPanel: some View {
        if viewModel.info.isEmpty == false {
            VStack(alignment: .leading, spacing: 14) {
                Text("О тайтле")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.74))

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(viewModel.info.elements.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 12) {
                            Text(item.key)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: 120, alignment: .leading)

                            Text(item.value)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.86))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appSurface(cornerRadius: 12)
        }
    }

    // MARK: - Related titles

    @ViewBuilder
    private var relatedTitlesSection: some View {
        if viewModel.relatedTitles.isEmpty == false {
            VStack(alignment: .leading, spacing: 12) {
                Label("Связанные тайтлы", systemImage: "rectangle.stack")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(viewModel.relatedTitles.prefix(10)) { item in
                        relatedTitleRow(item)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func relatedTitleRow(_ item: RelatedMediaTitle) -> some View {
        if item.isCurrent || item.url.isEmpty {
            relatedTitleContent(item, isCurrent: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .appSurface(cornerRadius: 10)
        } else {
            NavigationLink(value: item.media(fallbackCategory: viewModel.media.category, isSeries: viewModel.media.isSeries)) {
                relatedTitleContent(item, isCurrent: false)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
            .appButton(shape: .roundedRectangle(radius: 10))
        }
    }

    private func relatedTitleContent(_ item: RelatedMediaTitle, isCurrent: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: isCurrent ? "play.fill" : "play")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isCurrent ? .white.opacity(0.6) : .white)
                    .lineLimit(2)

                if let year = item.year, year.isEmpty == false {
                    Text(year)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)

            if let rating = item.rating {
                Text(rating)
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.green.opacity(0.72), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Episode schedule

    @ViewBuilder
    private var episodeScheduleSection: some View {
        if viewModel.media.isSeries, viewModel.episodeSchedule.isEmpty == false {
            VStack(alignment: .leading, spacing: 12) {
                Label("График выхода серий", systemImage: "calendar")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(viewModel.episodeSchedule.prefix(8).enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider()
                        }
                        episodeScheduleRow(item)
                    }
                }
                .padding(14)
                .appSurface(cornerRadius: 12)
            }
        }
    }

    private func episodeScheduleRow(_ item: EpisodeReleaseScheduleItem) -> some View {
        let metadata = item.episode.detailedEpisodeMetadata

        return HStack(alignment: .center, spacing: 14) {
            Image(systemName: item.isReleased ? "checkmark.circle.fill" : "calendar")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(item.isReleased ? .green : .secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                if item.title.isEmpty == false {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    Text(metadata.season)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)

                    if let episode = metadata.episode {
                        Text("• \(episode)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if item.dateText.isEmpty == false {
                Text(item.dateText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - Actions

    private func handleDownloadButton() {
        if viewModel.media.isSeries {
            isSeriesDownloadPresented = true
            return
        }

        guard let movieDownloadKey else { return }
        if case .completed = movieDownloadState {
            downloadCoordinator.revealCompletedDownload(for: movieDownloadKey)
            return
        }

        Task {
            let translationTitle = viewModel.currentTranslationTitle ?? "Озвучка"
            let suggestedFilename = "\(viewModel.displayTitle) - \(translationTitle) - \(viewModel.historyMedia.quality.rawValue).mp4"
            guard let destinationURL = await MacDownloadDestinationPicker.videoFile(
                suggestedFilename: suggestedFilename
            ) else { return }

            downloadCoordinator.enqueueMovie(
                key: movieDownloadKey,
                destinationURL: destinationURL,
                title: viewModel.displayTitle,
                subtitle: translationTitle
            )
        }
    }

    private func refreshTask() {
        Task {
            await viewModel.loadDetailedMedia()
            if let time = await viewModel.autoResumePlayback(from: autoResumePlaybackPosition) {
                play(from: time)
            }
        }
    }

    private func startPlayback(_ action: PlaybackStartAction) {
        Task {
            if let time = await viewModel.startPlayback(action) {
                play(from: time)
            }
        }
    }

    private func play(from time: Double) {
        playerStartTime = time
        presentPlayer()
    }

    private func presentPlayer() {
        playbackCoordinator.present(viewModel: viewModel, startTime: playerStartTime)
    }
}

/// Компактное описание с раскрывающимся «Подробнее» для macOS.
///
/// Без скрытых GeometryReader-измерений: показ «Подробнее» определяется
/// эвристикой по длине текста, а высоту занимает сам текст через
/// `fixedSize(vertical:)` — поэтому ничего не налезает на блоки ниже.
private struct ExpandableText: View {
    let text: String
    let collapsedLineLimit: Int

    @State private var isExpanded = false

    private let lineSpacing: CGFloat = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
                .multilineTextAlignment(.leading)
                .lineSpacing(lineSpacing)
                .lineLimit(isExpanded ? nil : collapsedLineLimit)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            if canToggle {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(isExpanded ? "Скрыть" : "Подробнее")
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                }
                .appButton(size: .small)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSurface(cornerRadius: 12)
    }

    private var canToggle: Bool {
        isExpanded || text.count > 220
    }
}
#endif
