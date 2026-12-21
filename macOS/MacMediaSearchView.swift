#if os(macOS)
import SwiftUI

struct MacMediaSearchView: View {
    @State private var text = ""
    @State private var viewModel: MediaSearchContentViewModel
    @State private var searchTask: Task<Void, Never>?

    init(viewModel: MediaSearchContentViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    pageHeader

                    if normalizedSearchText.isEmpty {
                        searchHint
                    }

                    MediaGrid(
                        medias: viewModel.newMedias,
                        columns: columns,
                        spacing: AppTheme.gridSpacing,
                        canLoadMore: viewModel.canLoadMore,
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
                .padding(.top, 24)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .allowsHitTesting(isBlockingOverlayPresented == false)
            .searchable(text: $text, prompt: Text("Поиск по всему каталогу"))
            .onChange(of: text) { _, newValue in
                searchTask?.cancel()
                searchTask = Task {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard Task.isCancelled == false else { return }
                    await viewModel.updateSearch(text: newValue)
                    await viewModel.submitSearch()
                }
            }
            .onFirstAppear {
                Task {
                    await viewModel.submitSearch()
                }
            }

            overlayView
        }
        .navigationDestination(for: Media.self) { media in
            MacDetailedMediaItemView(
                viewModel: DetailedMediaItemViewModel(media: media),
                bookmarkViewModel: bookmarkViewModel
            )
        }
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Поиск")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Найдите фильм или сериал в каталоге")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }

    private var searchHint: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.secondary)

            Text("Начните вводить название — результаты появятся здесь.")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appSurface(cornerRadius: 12)
    }

    @StateObject private var bookmarkViewModel = MediaBookmarksViewModel.shared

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

    @ViewBuilder
    private var overlayView: some View {
        if normalizedSearchText.isEmpty == false {
            MediaListOverlay(
                phase: viewModel.phase,
                emptyImage: Image(systemName: "magnifyingglass"),
                retry: refreshTask
            )
        }
    }

    private func refreshTask() {
        Task {
            await viewModel.searchMedias()
        }
    }

    private func loadMoreTask() {
        Task {
            await viewModel.loadMore()
        }
    }

    private var isBlockingOverlayPresented: Bool {
        normalizedSearchText.isEmpty == false && viewModel.phase.isBlockingOverlayPresented { $0.isEmpty }
    }

    private var normalizedSearchText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
#endif
