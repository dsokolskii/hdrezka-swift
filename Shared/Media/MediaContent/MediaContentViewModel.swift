import Foundation
import Observation

@MainActor
@Observable
final class MediaContentViewModel {
    var phase = DataFetchPhase<[Media]>.fetching
    private var medias: [Media] = []

    private let category: Category
    private let mediaRepository: MediaRepository

    private(set) var filters: [SubCategoryList]
    private(set) var genres: [SubCategoryList]
    private(set) var selectedFilter: SubCategoryList?
    private(set) var selectedGenre: SubCategoryList?

    private var page = 1
    private(set) var isFetching = true
    /// Растёт при каждой перезагрузке; ответы прошлых загрузок отбрасываются.
    private var generation = 0

    var newMedias: [Media] {
        medias
    }

    /// Title for the catalog banner. The new releases page has none: its list
    /// usually starts with the same title as the films page.
    var featuredMedia: Media? {
        guard category != .new else { return nil }
        return medias.first(where: { $0.category != .loadMore && $0.coverURL != nil })
            ?? medias.first(where: { $0.category != .loadMore })
    }

    var selectedSubCategory: SubCategoryList? {
        selectedFilter ?? selectedGenre
    }

    init(
        category: Category = .general,
        filters: [SubCategoryList] = [],
        genres: [SubCategoryList] = [],
        mediaRepository: MediaRepository
    ) {
        self.category = category
        self.filters = filters
        self.genres = genres
        self.mediaRepository = mediaRepository
        selectedFilter = Self.defaultFilter(from: filters)
        selectedGenre = nil
    }

    func setFilter(_ filter: SubCategoryList) async {
        selectedFilter = filter
        await loadMedias()
    }

    func setGenre(_ genre: SubCategoryList?) async {
        selectedGenre = genre
        await loadMedias()
    }
    
    func loadMedias() async {
        if Task.isCancelled { return }

        generation += 1
        let currentGeneration = generation
        isFetching = true

        let cached = await mediaRepository.cachedMediaList(
            category: category,
            filter: selectedFilter,
            genre: selectedGenre
        )
        guard currentGeneration == generation else { return }

        if let articles = cached {
            medias = articles
            phase = .fetchingNextPage(articles)
        } else {
            phase = .fetching
        }
        self.page = 1
        
        await loadData(page: page)
    }
    
    func loadMore() async {
        if isFetching == false {
            phase = .fetchingNextPage(newMedias)
            
            await loadData(page: page)
        }
    }
    
    private func loadData(page: Int = 1) async {
        let filter = selectedFilter
        let genre = selectedGenre
        let currentGeneration = generation

        isFetching = true
        defer {
            if currentGeneration == generation {
                isFetching = false
            }
        }
        do {
            let categoryMedias = try await mediaRepository.refreshMediaList(
                category: category,
                filter: filter,
                genre: genre,
                page: page
            )
            if Task.isCancelled || currentGeneration != generation { return }

            let currentMedias = page == 1 ? [] : newMedias.filter { $0.category != .loadMore }
            let updatedMedias = currentMedias + categoryMedias
            let displayMedias = categoryMedias.isEmpty ? updatedMedias : updatedMedias + [.empty]

            medias = displayMedias
            phase = .success(medias)
            self.page = page + 1
            
        } catch {
            if Task.isCancelled || currentGeneration != generation { return }
            if medias.isEmpty == false {
                phase = .success(medias)
            } else {
                phase = .failure(error)
            }
        }
    }

    private static func defaultFilter(from filters: [SubCategoryList]) -> SubCategoryList? {
        filters.first(where: \.isNowWatchingFilter)
            ?? filters.first(where: \.isPopularFilter)
            ?? filters.first
    }
}

private extension SubCategoryList {
    var isNowWatchingFilter: Bool {
        let normalizedName = normalizedFilterName
        let normalizedURI = uri.lowercased()

        return (normalizedName.contains("сейчас") && normalizedName.contains("смотр"))
            || normalizedURI.contains("watching")
            || normalizedURI.contains("now")
    }

    var isPopularFilter: Bool {
        let normalizedName = normalizedFilterName
        let normalizedURI = uri.lowercased()

        return normalizedName.contains("популяр")
            || normalizedName.contains("popular")
            || normalizedURI.contains("popular")
    }

    private var normalizedFilterName: String {
        name
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
