#if os(macOS)
import SwiftUI

struct MacMediaContentView: View {
    @State private var viewModel: MediaContentViewModel
    @StateObject private var bookmarkViewModel = MediaBookmarksViewModel.shared

    @State private var isFilterMenuPresented = false
    @State private var isGenreMenuPresented = false

    let pageTitle: String

    init(viewModel: MediaContentViewModel, pageTitle: String) {
        _viewModel = State(initialValue: viewModel)
        self.pageTitle = pageTitle
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let featuredMedia {
                        MediaHero(
                            coverURL: featuredMedia.coverURL,
                            eyebrow: pageTitle,
                            title: featuredMedia.title,
                            subtitle: featuredMedia.descriptionShort
                        ) {
                            NavigationLink(value: featuredMedia) {
                                Label("Подробнее", systemImage: "play.fill")
                            }
                            .appButton(.primary, size: .large)
                        }
                    }

                    VStack(alignment: .leading, spacing: 24) {
                        subcategoryRail

                        MediaGrid(
                            medias: mediaItems,
                            columns: columns,
                            spacing: AppTheme.gridSpacing,
                            loadMore: loadMoreTask
                        ) { media, _ in
                            NavigationLink(value: media) {
                                MediaCard(media: media, bookmarkViewModel: bookmarkViewModel)
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.bottom, 48)
                    }
                    .padding(.horizontal, AppTheme.pagePadding)
                }
                .padding(.top, featuredMedia == nil ? 24 : 0)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .allowsHitTesting(isBlockingOverlayPresented == false)

            overlayView
        }
        .onFirstAppear(refreshTask)
        .navigationDestination(for: Media.self) { media in
            MacDetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel
            )
        }
    }

    private var featuredMedia: Media? {
        viewModel.featuredMedia
    }

    private var columns: [GridItem] {
        [
            GridItem(
                .adaptive(
                    minimum: MediaItemViewView.coverSize.width,
                    maximum: MediaItemViewView.coverSize.width
                ),
                spacing: AppTheme.gridSpacing,
                alignment: .top
            )
        ]
    }

    private var mediaItems: [Media] {
        viewModel.newMedias.filter { $0.id != featuredMedia?.id }
    }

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
            Menu {
                ForEach(viewModel.filters) { filter in
                    Button {
                        guard filter != viewModel.selectedFilter else { return }

                        Task {
                            await viewModel.setFilter(filter)
                        }
                    } label: {
                        if filter == viewModel.selectedFilter {
                            Label(filter.name, systemImage: "checkmark")
                        } else {
                            Text(filter.name)
                        }
                    }
                }
            } label: {
                Label(
                    viewModel.selectedFilter?.name ?? viewModel.filters.first?.name ?? "Сортировка",
                    systemImage: "arrow.up.arrow.down.circle"
                )
                .frame(alignment: .leading)
            }
            .menuStyle(.button)
            .appButton(size: .large)
        }
    }

    @ViewBuilder
    private var genreMenu: some View {
        if viewModel.genres.isEmpty == false {
            Menu {
                Button {
                    Task {
                        await viewModel.setGenre(nil)
                    }
                } label: {
                    if viewModel.selectedGenre == nil {
                        Label("Все", systemImage: "checkmark")
                    } else {
                        Text("Все")
                    }
                }

                ForEach(viewModel.genres) { genre in
                    Button {
                        Task {
                            await viewModel.setGenre(genre)
                        }
                    } label: {
                        if genre == viewModel.selectedGenre {
                            Label(genre.name, systemImage: "checkmark")
                        } else {
                            Text(genre.name)
                        }
                    }
                }
            } label: {
                Label(viewModel.selectedGenre?.name ?? "Все", systemImage: "line.3.horizontal.decrease.circle")
                    .frame(alignment: .leading)
            }
            .menuStyle(.button)
            .appButton(size: .large)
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

    private var isBlockingOverlayPresented: Bool {
        viewModel.phase.isBlockingOverlayPresented { $0.isEmpty }
    }
}
#endif
