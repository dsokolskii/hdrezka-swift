import SwiftUI

struct MediaGrid<Card: View>: View {
    let medias: [Media]
    let columns: [GridItem]
    let spacing: CGFloat
    /// Для списков без элемента-маркера `.loadMore` (поиск).
    var canLoadMore = false
    let loadMore: () -> Void
    @ViewBuilder let card: (Media, Int) -> Card

    var body: some View {
        LazyVGrid(columns: columns, alignment: .center, spacing: spacing) {
            ForEach(Array(medias.enumerated()), id: \.element.id) { index, media in
                if media.category == .loadMore {
                    Color.clear
                        .frame(height: 1)
                        .onAppear(perform: loadMore)
                } else {
                    card(media, index)
                }
            }

            if canLoadMore {
                Color.clear
                    .frame(height: 1)
                    .onAppear(perform: loadMore)
            }
        }
    }
}

struct MediaCard: View {
    let media: Media
    @ObservedObject var bookmarkViewModel: MediaBookmarksViewModel

    var body: some View {
        MediaItemViewView(media: media, isBookmarked: bookmarkViewModel.isBookmarked(for: media))
            .frame(width: MediaItemViewView.coverSize.width, height: MediaItemViewView.coverSize.height)
    }
}

struct MediaListOverlay: View {
    let phase: DataFetchPhase<[Media]>
    var emptyImage: Image?
    let retry: () -> Void

    var body: some View {
        switch phase {
        case .fetching:
            LoadingPanel()
        case .success(let medias) where medias.isEmpty:
            EmptyPlaceholderView(text: "Ничего не найдено", image: emptyImage)
        case .failure(let error):
            RetryView(text: error.localizedDescription, retryAction: retry)
        default:
            EmptyView()
        }
    }
}
