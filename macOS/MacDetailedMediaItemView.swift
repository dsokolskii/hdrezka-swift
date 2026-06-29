#if os(macOS)
import SwiftUI

/// Нативная страница тайтла для macOS.
///
/// В отличие от растянутой tvOS-версии, здесь используется компактный
/// двухколоночный лейаут: слева постер и управление воспроизведением,
/// справа — заголовок, описание и факты. Кнопка «Назад» встроена в поток
/// страницы (вверху слева), а не висит прозрачным оверлеем.
struct MacDetailedMediaItemView: View {
    private enum PlaybackStartAction: Equatable {
        case play
        case resume
    }

    private let selectionIcon = "🟢"

    @EnvironmentObject private var navigationCoordinator: MacNavigationCoordinator

    @StateObject private var viewModel: DetailedMediaItemViewModel
    @StateObject private var bookmarkViewModel: MediaBookmarksViewModel

    @State private var isTranslationMenuPresented = false
    @State private var isBookmarkFolderMenuPresented = false
    @State private var isSeasonsMenuPresented = false
    @State private var isEpisodesMenuPresented = false
    @State private var isQualityMenuPresented = false
    @State private var isPlayerPresented = false
    @State private var playerStartTime: Double = 0
    @State private var didAttemptAutoPlayback = false
    @State private var preparingPlaybackAction: PlaybackStartAction?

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
        .navigationBarBackButtonHidden(true)
        .overlay(overlayView)
        .navigationDestination(for: Media.self) { media in
            MacDetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel
            )
        }
        .alert(
            "Не удалось обновить закладки",
            isPresented: Binding(
                get: { bookmarkViewModel.actionErrorMessage != nil },
                set: { isPresented in
                    if isPresented == false {
                        bookmarkViewModel.clearActionError()
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                bookmarkViewModel.clearActionError()
            }
        } message: {
            Text(bookmarkViewModel.actionErrorMessage ?? "Попробуйте еще раз.")
        }
        .alert(
            "Не удалось загрузить видео",
            isPresented: Binding(
                get: { viewModel.playbackErrorMessage != nil },
                set: { isPresented in
                    if isPresented == false {
                        viewModel.clearPlaybackError()
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                viewModel.clearPlaybackError()
            }
        } message: {
            Text(viewModel.playbackErrorMessage ?? "Попробуйте еще раз.")
        }
        .task {
            refreshTask()
        }
    }

    private var detailScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                contentRow

                relatedTitlesSection
                episodeScheduleSection
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 24)
            .padding(.bottom, 56)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            backButtonBar
        }
        .platformPlaybackPresentation(
            isPresented: $isPlayerPresented,
            onDismiss: {
                viewModel.refreshPlaybackState()
            },
            content: {
                PlaybackPlayerView(
                    viewModel: viewModel,
                    isPresented: $isPlayerPresented,
                    playerStartTime: $playerStartTime
                )
                .ignoresSafeArea()
                .transition(.move(edge: .bottom))
            }
        )
    }

    // MARK: - Back button

    private var backButtonBar: some View {
        HStack {
            Button {
                navigationCoordinator.pop()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Назад")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppTheme.pagePadding)
        .padding(.top, 40)
        .padding(.bottom, 4)
    }

    // MARK: - Main content row

    private var contentRow: some View {
        HStack(alignment: .top, spacing: 28) {
            leftColumn

            rightColumn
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
                    posterShape.fill(AppTheme.panel)
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.36))
                }
            }
        }
        .frame(width: 220, height: 330)
        .clipShape(posterShape)
        .overlay {
            posterShape
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
    }

    private var heroControlsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    Task {
                        if bookmarkViewModel.folders.isEmpty {
                            await bookmarkViewModel.load()
                        }
                        await bookmarkViewModel.refreshContainingFolders(for: viewModel.media)
                        isBookmarkFolderMenuPresented = true
                    }
                } label: {
                    Image(systemName: bookmarkViewModel.bookMarkIcon(for: viewModel.media))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(bookmarkViewModel.isBookmarked(for: viewModel.media) ? .yellow : .white)
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: 8))
                .controlSize(.small)
                .overlay {
                    if bookmarkViewModel.isBookmarked(for: viewModel.media) {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(.yellow.opacity(0.72), lineWidth: 2)
                    }
                }
                .disabled(viewModel.mediaID == nil || bookmarkViewModel.isUpdating)
                .alert("Папка закладок", isPresented: $isBookmarkFolderMenuPresented) {
                    bookmarkFolderMenu
                    cancelButton
                }

                Button {
                    startPlaybackFromBeginning()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text("Смотреть")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.accent)
                .controlSize(.small)
                .disabled(viewModel.isPreparingPlayback)
                .overlay {
                    if preparingPlaybackAction == .play {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }

            if viewModel.resumePlaybackPosition != nil {
                Button {
                    continuePlayback()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "forward.fill")
                        Text(viewModel.resumePlaybackCompactTitle)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(viewModel.isPreparingPlayback)
                .overlay {
                    if preparingPlaybackAction == .resume {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
        }
    }

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.media.isSeries ? "Сериал" : "Фильм")
                    .font(.caption.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)

                Text(displayTitle)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(3)

                if displaySubtitle.isEmpty == false {
                    Text(displaySubtitle)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            if viewModel.description.isEmpty == false {
                ExpandableText(text: viewModel.description, collapsedLineLimit: 4)
            }

            infoChipsRow
            factsGrid
        }
    }

    // MARK: - Info chips (translation / season / episode / quality)

    private var infoChipsRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let title = viewModel.currentTranslationTitle {
                    translationMenu(title: title)
                }

                if viewModel.streams?.qualities != nil {
                    qualityMenu
                }
            }

            if let seasons = viewModel.seasonsInCurrentTranslation, seasons.isEmpty == false {
                HStack(spacing: 8) {
                    seasonMenu

                    episodeMenu
                }
            }
        }
    }

    @ViewBuilder
    private func translationMenu(title: String) -> some View {
        Menu {
            translationMenuItems
        } label: {
            Label(title, systemImage: "quote.bubble")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
        .fixedSize()
    }

    private var qualityMenu: some View {
        Menu {
            qualitiesMenuItems
        } label: {
            Label(viewModel.historyMedia.quality.rawValue, systemImage: "slider.horizontal.3")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
        .fixedSize()
    }

    private var seasonMenu: some View {
        Menu {
            seasonsMenuItems
        } label: {
            Label(viewModel.currentSeasonTitle, systemImage: "square.stack.3d.up")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
        .fixedSize()
    }

    private var episodeMenu: some View {
        Menu {
            episodesMenuItems
        } label: {
            Label(viewModel.currentEpisodeTitle, systemImage: "rectangle.stack")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
        .fixedSize()
    }

    // MARK: - Facts grid

    @ViewBuilder
    private var factsGrid: some View {
        if viewModel.info.isEmpty == false {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(viewModel.info.elements.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(item.key)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .frame(width: 120, alignment: .leading)

                        Text(item.value)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(AppTheme.hairline.opacity(0.4), lineWidth: 1)
            }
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
                .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            NavigationLink(value: item.media(fallbackCategory: viewModel.media.category, isSeries: viewModel.media.isSeries)) {
                relatedTitleContent(item, isCurrent: false)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func relatedTitleContent(_ item: RelatedMediaTitle, isCurrent: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: isCurrent ? "play.fill" : "play")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18)

            Text(item.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isCurrent ? .white.opacity(0.6) : .white)
                .lineLimit(2)

            Spacer(minLength: 12)

            if let year = item.year {
                Text(year)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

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
                                .overlay(AppTheme.hairline.opacity(0.5))
                        }
                        episodeScheduleRow(item)
                    }
                }
                .padding(14)
                .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(AppTheme.hairline.opacity(0.4), lineWidth: 1)
                }
            }
        }
    }

    private func episodeScheduleRow(_ item: EpisodeReleaseScheduleItem) -> some View {
        let metadata = episodeMetadata(for: item.episode)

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

    // MARK: - Display helpers

    private var displayTitle: String {
        viewModel.title.isEmpty ? viewModel.media.title : viewModel.title
    }

    private var displaySubtitle: String {
        if viewModel.originalTitle.isEmpty == false {
            return viewModel.originalTitle
        }

        return viewModel.media.descriptionShort.isEmpty
            ? "Выберите озвучку, сезон, эпизод и качество перед запуском."
            : viewModel.media.descriptionShort
    }

    private func episodeMetadata(for text: String) -> (season: String, episode: String?) {
        let normalized = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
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

    // MARK: - Overlay

    @ViewBuilder
    private var overlayView: some View {
        switch viewModel.phase {
        case .fetching:
            LoadingPanel()
        case .failure(let error):
            RetryView(text: error.localizedDescription, retryAction: refreshTask)
        default:
            EmptyView()
        }
    }

    // MARK: - Menus

    @ViewBuilder
    private var bookmarkFolderMenu: some View {
        ForEach(bookmarkViewModel.folders) { folder in
            let isSelected = bookmarkViewModel.isBookmarked(viewModel.media, in: folder)

            Button {
                guard let mediaID = viewModel.mediaID else { return }

                Task {
                    if isSelected {
                        await bookmarkViewModel.removeBookmark(media: viewModel.media, mediaID: mediaID, from: folder.id)
                    } else {
                        await bookmarkViewModel.addBookmark(media: viewModel.media, mediaID: mediaID, to: folder.id)
                    }
                }
            } label: {
                Text(isSelected ? "\(selectionIcon)  \(folder.name)" : folder.name)
            }
        }
    }

    @ViewBuilder
    private var translationMenuItems: some View {
        let items = viewModel.translations
        let currentTitle = viewModel.currentTranslationTitle

        ForEach(Array(zip(items.values.indices, items)), id: \.0) { _, translation in
            Button {
                Task {
                    await selectTranslation(id: translation.key)
                }
            } label: {
                if currentTitle == translation.value {
                    Text("\(selectionIcon)  \(translation.value)")
                } else {
                    Text(translation.value)
                }
            }
        }
    }

    @ViewBuilder
    private var seasonsMenuItems: some View {
        if let seasons = viewModel.seasonsInCurrentTranslation {
            let items = seasons.keys.compactMap({ Int($0) })
            let currentTitle = viewModel.currentSeasonTitle

            ForEach(items, id: \.self) { item in
                let name = seasons[item] ?? ""
                Button {
                    Task {
                        await selectSeason(id: item)
                    }
                } label: {
                    if currentTitle == name {
                        Text("\(selectionIcon)  \(name)")
                    } else {
                        Text(name)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var episodesMenuItems: some View {
        if let episodes = viewModel.episodes {
            let currentTitle = viewModel.currentEpisodeTitle

            ForEach(episodes, id: \.id) { episode in
                Button {
                    Task {
                        await selectEpisode(id: episode.id)
                    }
                } label: {
                    if currentTitle == episode.title {
                        Text("\(selectionIcon)  \(episode.title)")
                    } else {
                        Text(episode.title)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var qualitiesMenuItems: some View {
        if let qualities = viewModel.streams?.qualities {
            let currentTitle = viewModel.historyMedia.quality.rawValue

            ForEach(qualities, id: \.rawValue) { quality in
                Button {
                    Task {
                        viewModel.setQuality(quality)
                    }
                } label: {
                    if currentTitle == quality.rawValue {
                        Text("\(selectionIcon)  \(quality.rawValue)")
                    } else {
                        Text(quality.rawValue)
                    }
                }
            }
        }
    }

    private var cancelButton: some View {
        Button(role: .cancel) {} label: {
            Text("Отмена")
        }
    }

    // MARK: - Actions

    private func selectTranslation(id: Int) async {
        do {
            try await viewModel.setCurrentTranslation(id: id)
        } catch {
            viewModel.presentPlaybackError(error)
        }
    }

    private func selectSeason(id: Int) async {
        do {
            try await viewModel.setCurrentSeason(id: id)
        } catch {
            viewModel.presentPlaybackError(error)
        }
    }

    private func selectEpisode(id: Int) async {
        do {
            try await viewModel.setCurrentEpisode(id: id)
        } catch {
            viewModel.presentPlaybackError(error)
        }
    }

    private func refreshTask() {
        Task {
            await viewModel.loadDetailedMedia()
            startAutoResumePlaybackIfNeeded()
        }
    }

    private func startAutoResumePlaybackIfNeeded() {
        guard didAttemptAutoPlayback == false else { return }
        guard let requestedStartPosition = autoResumePlaybackPosition else { return }
        guard requestedStartPosition >= 0 else { return }
        guard viewModel.phase.value != nil else { return }

        didAttemptAutoPlayback = true

        Task {
            if await viewModel.preparePlayback() {
                let fallbackPosition = viewModel.resumePlaybackPosition ?? 0
                playerStartTime = requestedStartPosition > 0 ? requestedStartPosition : fallbackPosition
                isPlayerPresented = true
            }
        }
    }

    private func startPlaybackFromBeginning() {
        Task {
            preparingPlaybackAction = .play
            defer { preparingPlaybackAction = nil }

            if await viewModel.preparePlayback() {
                playerStartTime = 0
                viewModel.clearPlaybackProgress()
                isPlayerPresented = true
            }
        }
    }

    private func continuePlayback() {
        Task {
            preparingPlaybackAction = .resume
            defer { preparingPlaybackAction = nil }

            if await viewModel.preparePlayback() {
                playerStartTime = viewModel.resumePlaybackPosition ?? 0
                isPlayerPresented = true
            }
        }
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
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AppTheme.hairline.opacity(0.4), lineWidth: 1)
        }
    }

    private var canToggle: Bool {
        isExpanded || text.count > 220
    }
}
#endif
