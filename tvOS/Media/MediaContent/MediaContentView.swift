import Observation
import SwiftUI

struct MediaContentView: View {
    private enum FocusTarget: Hashable {
        case filter
        case genre
        case media(String)
    }

    @State private var viewModel: MediaContentViewModel

    @StateObject private var bookmarkViewModel = MediaBookmarksViewModel.shared
    @State private var isFilterMenuPresented = false
    @State private var isGenreMenuPresented = false
    private let onMoveLeftToProfileMenu: () -> Void
    @FocusState private var focusedTarget: FocusTarget?

    private let columns = Array(
        repeating: GridItem(.fixed(MediaItemViewView.coverSize.width), spacing: AppTheme.gridSpacing),
        count: 5
    )

    init(
        viewModel: MediaContentViewModel,
        onMoveLeftToProfileMenu: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onMoveLeftToProfileMenu = onMoveLeftToProfileMenu
    }
    
    var body: some View {
        ZStack {
            catalogPage(showSubcategoryRail: true)
                .screenBackground()
                .allowsHitTesting(isBlockingOverlayPresented == false)

            overlayView
        }
        .onFirstAppear(refreshTask)
    }

    private func catalogPage(showSubcategoryRail: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                if let featuredMedia {
                    MediaHero(
                        coverURL: featuredMedia.coverURL,
                        eyebrow: featuredMedia.isSeries ? "Сериал" : "Фильм",
                        title: featuredMedia.title,
                        subtitle: featuredSubtitle
                    ) {
                        NavigationLink(value: DetailRoute(media: featuredMedia)) {
                            Label("Подробнее", systemImage: "play.fill")
                        }
                        .appButton(.primary, size: .large)
                        .focused($focusedTarget, equals: .media(featuredMedia.id))
                        .onMoveLeftToProfileMenu(true, perform: onMoveLeftToProfileMenu)
                    }
                }

                if showSubcategoryRail {
                    subcategoryRail
                }

                MediaGrid(
                    medias: viewModel.newMedias.filter { $0.id != featuredMedia?.id },
                    columns: columns,
                    spacing: AppTheme.gridSpacing,
                    loadMore: loadMoreTask
                ) { media, index in
                    NavigationLink(value: DetailRoute(media: media)) {
                        MediaCard(media: media, bookmarkViewModel: bookmarkViewModel)
                    }
                    .buttonStyle(.borderless)
                    .focused($focusedTarget, equals: .media(media.id))
                    .onMoveLeftToProfileMenu(isLeadingGridColumn(index), perform: onMoveLeftToProfileMenu)
                }
                .padding(.bottom, 48)
            }
            .padding(.horizontal, AppTheme.pagePadding)
            .padding(.top, 34)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var subcategoryRail: some View {
        HStack(spacing: 24) {
            filterMenu
            genreMenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var filterMenu: some View {
        if viewModel.filters.isEmpty == false {
            Button {
                isFilterMenuPresented = true
            } label: {
                Label(viewModel.selectedFilter?.name ?? viewModel.filters.first?.name ?? "Сортировка", systemImage: "arrow.up.arrow.down.circle")
                    .frame(alignment: .leading)
            }
            .appButton(size: .small)
            .focused($focusedTarget, equals: .filter)
            .onMoveLeftToProfileMenu(true, perform: onMoveLeftToProfileMenu)
            .alert("Сортировка", isPresented: $isFilterMenuPresented) {
                ForEach(viewModel.filters) { filter in
                    Button {
                        guard filter != viewModel.selectedFilter else { return }

                        Task {
                            await viewModel.setFilter(filter)
                        }
                    } label: {
                        Text(filter.name)
                    }
                }

                Button("Отмена", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var genreMenu: some View {
        if viewModel.genres.isEmpty == false {
            Button {
                isGenreMenuPresented = true
            } label: {
                Label(viewModel.selectedGenre?.name ?? "Все", systemImage: "line.3.horizontal.decrease.circle")
                    .frame(alignment: .leading)
            }
            .appButton(size: .small)
            .focused($focusedTarget, equals: .genre)
            .onMoveLeftToProfileMenu(viewModel.filters.isEmpty, perform: onMoveLeftToProfileMenu)
            .alert("Категория", isPresented: $isGenreMenuPresented) {
                Button {
                    Task {
                        await viewModel.setGenre(nil)
                    }
                } label: {
                    Text("Все")
                }

                ForEach(viewModel.genres) { genre in
                    Button {
                        Task {
                            await viewModel.setGenre(genre)
                        }
                    } label: {
                        Text(genre.name)
                    }
                }

                Button("Отмена", role: .cancel) {}
            }
        }
    }
    
    private var overlayView: some View {
        MediaListOverlay(phase: viewModel.phase, retry: refreshTask)
    }

    private func refreshTask() {
        Task {
            await viewModel.loadMedias()
        }
    }
    
    private func loadMoreTask() {
        Task {
            await viewModel.loadMore()
        }
    }

    private func isLeadingGridColumn(_ index: Int) -> Bool {
        index.isMultiple(of: columns.count)
    }

    private var featuredMedia: Media? {
        viewModel.newMedias.first(where: { $0.category != .loadMore && $0.coverURL != nil })
            ?? viewModel.newMedias.first(where: { $0.category != .loadMore })
    }

    private var featuredSubtitle: String {
        [viewModel.selectedFilter?.name, featuredMedia?.descriptionShort]
            .compactMap { $0 }
            .filter { $0.isEmpty == false }
            .joined(separator: " · ")
    }

    private var isBlockingOverlayPresented: Bool {
        viewModel.phase.isBlockingOverlayPresented { $0.isEmpty }
    }
}

struct MediaHomeShelfDescriptor {
    let category: Category
    let title: String
}

struct MediaHomeShelfItem: Identifiable {
    let media: Media
    let progress: Double?
    let autoResumePlaybackPosition: Double?
    /// Идентификатор тайтла в истории просмотра. Не-nil только для подборки
    /// «Продолжить просмотр» — используется для удаления из подборки.
    let mediaId: Int?

    var id: String {
        media.id
    }
}

struct MediaHomeShelf: Identifiable {
    let descriptor: MediaHomeShelfDescriptor
    let items: [MediaHomeShelfItem]

    var id: Category {
        descriptor.category
    }
}

@MainActor
@Observable
final class MediaHomeViewModel {
    var phase = DataFetchPhase<[MediaHomeShelf]>.fetching

    private let descriptors: [MediaHomeShelfDescriptor]
    private let mediaRepository: MediaRepository

    var shelves: [MediaHomeShelf] {
        phase.value ?? []
    }

    init(mediaRepository: MediaRepository) {
        self.descriptors = Self.defaultDescriptors
        self.mediaRepository = mediaRepository
    }

    /// Полностью удаляет тайтл из истории просмотра и подборки «Продолжить просмотр».
    func removeFromShelf(mediaId: Int) {
        ContinueWatchingHistorySync.removeFromHistory(mediaId: mediaId)

        guard case .success(let shelves) = phase else { return }

        var updatedShelves: [MediaHomeShelf] = []
        for shelf in shelves {
            guard shelf.descriptor.category == .general else {
                updatedShelves.append(shelf)
                continue
            }

            let filteredItems = shelf.items.filter { $0.mediaId != mediaId }
            if filteredItems.isEmpty {
                // Полка опустела — убираем её целиком.
                continue
            }
            updatedShelves.append(
                MediaHomeShelf(descriptor: shelf.descriptor, items: filteredItems)
            )
        }

        phase = .success(updatedShelves)
    }

    func load() async {
        if Task.isCancelled { return }

        let cachedShelves = await loadCachedShelves()
        if Task.isCancelled { return }

        phase = cachedShelves.isEmpty ? .fetching : .fetchingNextPage(cachedShelves)

        var refreshedShelves: [MediaHomeShelf] = continueWatchingShelf().map { [$0] } ?? []
        var firstError: Error?

        for descriptor in descriptors {
            do {
                let medias = try await mediaRepository.refreshSlider(
                    category: descriptor.category
                )

                if Task.isCancelled { return }

                guard medias.isEmpty == false else {
                    continue
                }

                refreshedShelves.append(Self.makeShelf(from: descriptor, medias: medias))
            } catch {
                if Task.isCancelled { return }
                if firstError == nil {
                    firstError = error
                }
            }
        }

        if refreshedShelves.isEmpty == false {
            phase = .success(refreshedShelves)
        } else if cachedShelves.isEmpty == false {
            phase = .success(cachedShelves)
        } else if let firstError {
            phase = .failure(firstError)
        } else {
            phase = .success([])
        }
    }

    private func loadCachedShelves() async -> [MediaHomeShelf] {
        var cachedShelves: [MediaHomeShelf] = continueWatchingShelf().map { [$0] } ?? []

        for descriptor in descriptors {
            guard
                let medias = await mediaRepository.cachedSlider(
                    category: descriptor.category
                ),
                medias.isEmpty == false
            else {
                continue
            }

            cachedShelves.append(Self.makeShelf(from: descriptor, medias: medias))
        }

        return cachedShelves
    }

    private static func makeShelf(from descriptor: MediaHomeShelfDescriptor, medias: [Media]) -> MediaHomeShelf {
        MediaHomeShelf(
            descriptor: descriptor,
            items: Array(medias.prefix(12)).map {
                MediaHomeShelfItem(media: $0, progress: nil, autoResumePlaybackPosition: nil, mediaId: nil)
            }
        )
    }

    private func continueWatchingShelf() -> MediaHomeShelf? {
        let items = (ContinueWatchingStore.load()?.items ?? [])
            .sorted { $0.updatedAt > $1.updatedAt }
            .prefix(12)
            .map { item in
                MediaHomeShelfItem(
                    media: Media(
                        title: item.title,
                        url: item.mediaURL,
                        descriptionShort: item.subtitle,
                        description: nil,
                        coverUrl: item.coverURL,
                        seriesInfo: item.isSeries ? seriesInfo(for: item) : nil,
                        category: item.isSeries ? .series : .films,
                        quality: .unknown
                    ),
                    progress: min(max(item.progress, 0), 1),
                    autoResumePlaybackPosition: item.playbackPosition,
                    mediaId: item.mediaId
                )
            }

        guard items.isEmpty == false else {
            return nil
        }

        return MediaHomeShelf(
            descriptor: MediaHomeShelfDescriptor(
                category: .general,
                title: "Продолжить просмотр"
            ),
            items: items
        )
    }

    private func seriesInfo(for item: ContinueWatchingPayload.Item) -> String? {
        let parts = [item.seasonTitle, item.episodeTitle]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }

        if parts.isEmpty {
            return "Сериал"
        }

        return parts.joined(separator: " • ")
    }

    private static let defaultDescriptors = [
        MediaHomeShelfDescriptor(
            category: .films,
            title: "Фильмы"
        ),
        MediaHomeShelfDescriptor(
            category: .series,
            title: "Сериалы"
        ),
        MediaHomeShelfDescriptor(
            category: .animation,
            title: "Аниме"
        ),
        MediaHomeShelfDescriptor(
            category: .cartoons,
            title: "Мультфильмы"
        )
    ]
}

struct MediaHomeView: View {
    private enum FocusTarget: Hashable {
        case media(String)
    }

    @State private var viewModel: MediaHomeViewModel
    @StateObject private var bookmarkViewModel = MediaBookmarksViewModel.shared

    /// Тайтл для программного открытия страницы (действие «Перейти» из контекстного меню).
    @State private var detailNavigation: Media?

    /// Позиции продолжения просмотра, привязанные к id медиа — передаются на
    /// страницу тайтла при открытии с полки «Продолжить просмотр».
    /// Используется словарь, т.к. value-based навигация передаёт только `Media`.
    @State private var pendingResumePositions: [String: Double] = [:]

    private let onMoveLeftToProfileMenu: () -> Void
    @FocusState private var focusedTarget: FocusTarget?

    init(
        viewModel: MediaHomeViewModel,
        onMoveLeftToProfileMenu: @escaping () -> Void = {}
    ) {
        _viewModel = State(initialValue: viewModel)
        self.onMoveLeftToProfileMenu = onMoveLeftToProfileMenu
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: homeShelfSpacing) {
                    if let featuredShelf, let featuredItem {
                        featuredShelfHero(shelf: featuredShelf, item: featuredItem)
                    }

                    ForEach(viewModel.shelves) { shelf in
                        if shelf.id != featuredShelf?.id || shelf.items.contains(where: { $0.id != featuredItem?.id }) {
                            shelfSection(shelf)
                        }
                    }
                }
                .padding(.top, homeTopPadding)
                .padding(.bottom, 48)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .allowsHitTesting(isBlockingOverlayPresented == false)

            overlayView
        }
        .onFirstAppear(refreshTask)
        #if os(macOS)
        .navigationDestination(for: Media.self) { media in
            MacDetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel,
                autoResumePlaybackPosition: pendingResumePositions[media.id]
            )
            .onDisappear {
                pendingResumePositions.removeValue(forKey: media.id)
            }
        }
        #endif
        .navigationDestination(item: $detailNavigation) { media in
            #if os(macOS)
            MacDetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel,
                autoResumePlaybackPosition: pendingResumePositions[media.id]
            )
            .onDisappear {
                pendingResumePositions.removeValue(forKey: media.id)
            }
            #else
            DetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel,
                onMoveLeftToProfileMenu: onMoveLeftToProfileMenu
            )
            #endif
        }
    }

    private var homeShelfSpacing: CGFloat {
        #if os(macOS)
        28
        #else
        38
        #endif
    }

    private var homeTopPadding: CGFloat {
        #if os(macOS)
        24
        #else
        34
        #endif
    }

    private var featuredShelf: MediaHomeShelf? {
        viewModel.shelves.first(where: { $0.items.isEmpty == false })
    }

    private var featuredItem: MediaHomeShelfItem? {
        featuredShelf?.items.first(where: { $0.media.coverURL != nil })
            ?? featuredShelf?.items.first
    }

    private func featuredShelfHero(shelf: MediaHomeShelf, item: MediaHomeShelfItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            MediaHero(
                coverURL: item.media.coverURL,
                eyebrow: item.progress == nil ? shelf.descriptor.title : "Продолжить просмотр",
                title: item.media.title,
                subtitle: item.media.descriptionShort
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    #if os(macOS)
                    NavigationLink(value: item.media) {
                        Label(item.progress == nil ? "Подробнее" : "Продолжить", systemImage: "play.fill")
                    }
                    .appButton(.primary, size: .large)
                    .simultaneousGesture(TapGesture().onEnded {
                        pendingResumePositions[item.media.id] = item.autoResumePlaybackPosition
                    })
                    #else
                    NavigationLink(value: DetailRoute(
                        media: item.media,
                        autoResumePlaybackPosition: item.autoResumePlaybackPosition
                    )) {
                        Label(item.progress == nil ? "Подробнее" : "Продолжить", systemImage: "play.fill")
                    }
                    .appButton(.primary, size: .large)
                    .focused($focusedTarget, equals: .media(item.media.id))
                    .onMoveLeftToProfileMenu(true, perform: onMoveLeftToProfileMenu)
                    #endif

                    if let progress = item.progress {
                        ProgressView(value: progress)
                            .tint(.white)
                            .frame(maxWidth: 340)
                            .accessibilityLabel("Просмотрено \(Int(progress * 100)) процентов")
                    }
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)
        }
    }

    private func shelfSection(_ shelf: MediaHomeShelf) -> some View {
        VStack(alignment: .leading, spacing: shelfHeaderSpacing) {
            HStack(spacing: 16) {
                Image(systemName: shelf.descriptor.category.homeShelfIcon)
                    .font(.system(size: shelfIconSize, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: shelfIconSlot, height: shelfIconSlot)

                VStack(alignment: .leading, spacing: 4) {
                    Text(shelf.descriptor.title)
                        .font(.system(size: shelfTitleSize, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, AppTheme.pagePadding)

            ScrollView(.horizontal) {
                LazyHStack(spacing: AppTheme.gridSpacing) {
                    let shelfItems = shelf.id == featuredShelf?.id
                        ? shelf.items.filter { $0.id != featuredItem?.id }
                        : shelf.items
                    ForEach(Array(shelfItems.enumerated()), id: \.element.id) { index, item in
                        let media = item.media
                        let isBookmarked = bookmarkViewModel.isBookmarked(for: media)

                        Group {
                            #if os(macOS)
                            NavigationLink(value: media) {
                                shelfItemLabel(media: media, isBookmarked: isBookmarked, progress: item.progress)
                            }
                            .buttonStyle(.borderless)
                            .simultaneousGesture(TapGesture().onEnded {
                                pendingResumePositions[media.id] = item.autoResumePlaybackPosition
                            })
                            #else
                            NavigationLink(value: DetailRoute(
                                media: media,
                                autoResumePlaybackPosition: item.autoResumePlaybackPosition
                            )) {
                                shelfItemLabel(media: media, isBookmarked: isBookmarked, progress: item.progress)
                            }
                            .buttonStyle(.borderless)
                            #endif
                        }
                        .frame(
                            width: item.progress == nil ? MediaItemViewView.coverSize.width : shelfCardSize.width,
                            height: item.progress == nil ? MediaItemViewView.coverSize.height : shelfCardSize.height
                        )
                        .focused($focusedTarget, equals: .media(media.id))
                        .onMoveLeftToProfileMenu(index == 0, perform: onMoveLeftToProfileMenu)
                        .contextMenu {
                            if let mediaId = item.mediaId {
                                Button {
                                    #if os(macOS)
                                    pendingResumePositions[media.id] = item.autoResumePlaybackPosition
                                    #endif
                                    detailNavigation = media
                                } label: {
                                    Label("Перейти", systemImage: "rectangle.on.rectangle")
                                }

                                Button(role: .destructive) {
                                    viewModel.removeFromShelf(mediaId: mediaId)
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.leading, AppTheme.pagePadding)
                .padding(.trailing, AppTheme.pagePadding)
                .padding(.vertical, 10)
            }
            #if os(tvOS)
            .scrollClipDisabled()
            #endif
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    @ViewBuilder
    private func shelfItemLabel(media: Media, isBookmarked: Bool, progress: Double?) -> some View {
        if let progress {
            MediaResumeCard(
                media: media,
                progress: progress,
                isBookmarked: isBookmarked
            )
            .frame(width: shelfCardSize.width, height: shelfCardSize.height)
        } else {
            MediaItemViewView(media: media, isBookmarked: isBookmarked)
                .frame(
                    width: MediaItemViewView.coverSize.width,
                    height: MediaItemViewView.coverSize.height
                )
        }
    }

    private var shelfCardSize: CGSize {
        #if os(macOS)
        CGSize(width: 336, height: 190)
        #else
        CGSize(width: 420, height: 236)
        #endif
    }

    private var shelfHeaderSpacing: CGFloat {
        #if os(macOS)
        14
        #else
        18
        #endif
    }

    private var shelfIconSize: CGFloat {
        #if os(macOS)
        18
        #else
        20
        #endif
    }

    private var shelfIconSlot: CGFloat {
        #if os(macOS)
        34
        #else
        54
        #endif
    }

    private var shelfTitleSize: CGFloat {
        #if os(macOS)
        22
        #else
        34
        #endif
    }

    @ViewBuilder
    private var overlayView: some View {
        switch viewModel.phase {
        case .fetching:
            LoadingPanel()
        case .success(let shelves) where shelves.isEmpty:
            EmptyPlaceholderView(text: "Нет подборок", image: nil)
        case .failure(let error):
            RetryView(text: error.localizedDescription, retryAction: refreshTask)
        default:
            EmptyView()
        }
    }

    private func refreshTask() {
        Task {
            await viewModel.load()
        }
    }

    private var isBlockingOverlayPresented: Bool {
        viewModel.phase.isBlockingOverlayPresented { $0.isEmpty }
    }
}

private extension Category {
    var homeShelfIcon: String {
        switch self {
        case .general:
            "clock.arrow.trianglehead.counterclockwise.rotate.90"
        case .films:
            "film.stack.fill"
        case .series:
            "tv.fill"
        case .animation:
            "sparkles.tv.fill"
        case .cartoons:
            "popcorn.fill"
        default:
            "play.square.stack.fill"
        }
    }
}

struct MediaNewContentView_Previews: PreviewProvider {
    static var previews: some View {
        MediaContentView(viewModel: AppContainer.live.makeMediaContentViewModel())
    }
}
