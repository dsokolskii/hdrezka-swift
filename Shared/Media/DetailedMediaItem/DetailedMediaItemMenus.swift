import SwiftUI

/// Содержимое меню страницы тайтла. Кнопки-открывашки остаются за платформой.
struct MenuChoiceButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isSelected {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}

struct BookmarkFolderMenuItems: View {
    @ObservedObject var viewModel: DetailedMediaItemViewModel
    @ObservedObject var bookmarkViewModel: MediaBookmarksViewModel

    var body: some View {
        ForEach(bookmarkViewModel.folders) { folder in
            let isSelected = bookmarkViewModel.isBookmarked(viewModel.media, in: folder)

            MenuChoiceButton(title: folder.name, isSelected: isSelected) {
                guard let mediaID = viewModel.mediaID else { return }

                Task {
                    if isSelected {
                        await bookmarkViewModel.removeBookmark(media: viewModel.media, mediaID: mediaID, from: folder.id)
                    } else {
                        await bookmarkViewModel.addBookmark(media: viewModel.media, mediaID: mediaID, to: folder.id)
                    }
                }
            }
        }
    }
}

struct TranslationMenuItems: View {
    @ObservedObject var viewModel: DetailedMediaItemViewModel

    var body: some View {
        ForEach(Array(viewModel.translations.enumerated()), id: \.offset) { _, translation in
            MenuChoiceButton(
                title: translation.value,
                isSelected: viewModel.currentTranslationTitle == translation.value
            ) {
                Task { await viewModel.selectTranslation(id: translation.key) }
            }
        }
    }
}

struct SeasonMenuItems: View {
    @ObservedObject var viewModel: DetailedMediaItemViewModel

    var body: some View {
        if let seasons = viewModel.seasonsInCurrentTranslation {
            ForEach(seasons.keys.compactMap({ Int($0) }), id: \.self) { seasonID in
                MenuChoiceButton(
                    title: seasons[seasonID] ?? "",
                    isSelected: viewModel.currentSeasonTitle == seasons[seasonID]
                ) {
                    Task { await viewModel.selectSeason(id: seasonID) }
                }
            }
        }
    }
}

struct EpisodeMenuItems: View {
    @ObservedObject var viewModel: DetailedMediaItemViewModel

    var body: some View {
        if let episodes = viewModel.episodes {
            ForEach(episodes, id: \.id) { episode in
                MenuChoiceButton(
                    title: episode.title,
                    isSelected: viewModel.currentEpisodeTitle == episode.title
                ) {
                    Task { await viewModel.selectEpisode(id: episode.id) }
                }
            }
        }
    }
}

struct QualityMenuItems: View {
    @ObservedObject var viewModel: DetailedMediaItemViewModel

    var body: some View {
        if let qualities = viewModel.streams?.qualities {
            ForEach(qualities, id: \.rawValue) { quality in
                MenuChoiceButton(
                    title: quality.rawValue,
                    isSelected: viewModel.historyMedia.quality == quality
                ) {
                    viewModel.setQuality(quality)
                }
            }
        }
    }
}
