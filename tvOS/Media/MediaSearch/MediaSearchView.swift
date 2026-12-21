import SwiftUI

struct MediaSearchView: View {
    @State private var text: String = ""

    @State private var viewModel: MediaSearchContentViewModel
    @State private var searchTask: Task<Void, Never>?
    private let onMoveLeftToProfileMenu: () -> Void

    init(viewModel: MediaSearchContentViewModel, onMoveLeftToProfileMenu: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onMoveLeftToProfileMenu = onMoveLeftToProfileMenu
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 80)
            VStack(spacing: 12) {
                MediaSearchContentView(
                    viewModel: viewModel,
                    onMoveLeftToProfileMenu: onMoveLeftToProfileMenu
                )
            }
            .onChange(of: text) { _, newValue in
                searchTask?.cancel()
                searchTask = Task {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard Task.isCancelled == false else { return }
                    await viewModel.updateSearch(text: newValue)
                    await viewModel.submitSearch()
                }
            }
            .searchable(text: $text, prompt: "Поиск по всему каталогу")
            .onFirstAppear {
                Task {
                    await viewModel.submitSearch()
                }
            }
        }
        .screenBackground()
    }
}

struct MediaSearchContentView: View {
    let viewModel: MediaSearchContentViewModel
    let onMoveLeftToProfileMenu: () -> Void

    @StateObject private var bookmarkViewModel = MediaBookmarksViewModel.shared
    private let columns = Array(
        repeating: GridItem(.fixed(MediaItemViewView.coverSize.width), spacing: AppTheme.gridSpacing),
        count: 5
    )

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    SectionHeader(
                        eyebrow: "Поиск",
                        title: "Найти фильм или сериал",
                        subtitle: "Результаты выглядят как единая витрина: крупные постеры, мягкий свет и быстрые действия."
                    )

                    MediaGrid(
                        medias: viewModel.newMedias,
                        columns: columns,
                        spacing: AppTheme.gridSpacing,
                        canLoadMore: viewModel.canLoadMore,
                        loadMore: loadMoreTask
                    ) { media, index in
                        NavigationLink {
                            DetailedMediaItemView(
                                viewModel: DetailedMediaItemViewModel(media: media),
                                bookmarkViewModel: bookmarkViewModel,
                                onMoveLeftToProfileMenu: onMoveLeftToProfileMenu
                            )
                        } label: {
                            MediaCard(media: media, bookmarkViewModel: bookmarkViewModel)
                        }
                        .focusEffectDisabled()
                        .buttonStyle(.borderless)
                        .onMoveLeftToProfileMenu(isLeadingGridColumn(index), perform: onMoveLeftToProfileMenu)
                    }
                    .padding(.bottom, 48)
                }
                .padding(.horizontal, AppTheme.pagePadding)
                .padding(.top, 34)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .allowsHitTesting(isBlockingOverlayPresented == false)

            overlayView
        }
    }

    private var overlayView: some View {
        MediaListOverlay(phase: viewModel.phase, retry: refreshTask)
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

    private func isLeadingGridColumn(_ index: Int) -> Bool {
        index.isMultiple(of: columns.count)
    }

    private var isBlockingOverlayPresented: Bool {
        viewModel.phase.isBlockingOverlayPresented { $0.isEmpty }
    }
}

struct MediaSearchView_Previews: PreviewProvider {
    static var previews: some View {
        MediaSearchView(viewModel: AppContainer.live.makeSearchViewModel())
    }
}
