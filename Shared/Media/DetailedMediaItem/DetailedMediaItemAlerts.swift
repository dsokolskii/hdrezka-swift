import SwiftUI

struct DetailedMediaItemAlerts: ViewModifier {
    @ObservedObject var viewModel: DetailedMediaItemViewModel
    @ObservedObject var bookmarkViewModel: MediaBookmarksViewModel

    let retry: () -> Void

    func body(content: Content) -> some View {
        content
            .overlay { statusOverlay }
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
                Button("Хорошо", role: .cancel) {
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
                Button("Хорошо", role: .cancel) {
                    viewModel.clearPlaybackError()
                }
            } message: {
                Text(viewModel.playbackErrorMessage ?? "Попробуйте еще раз.")
            }
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch viewModel.phase {
        case .fetching:
            LoadingPanel()
        case .failure(let error):
            RetryView(text: error.localizedDescription, retryAction: retry)
        default:
            EmptyView()
        }
    }
}

extension View {
    func detailedMediaItemAlerts(
        viewModel: DetailedMediaItemViewModel,
        bookmarkViewModel: MediaBookmarksViewModel,
        retry: @escaping () -> Void
    ) -> some View {
        modifier(DetailedMediaItemAlerts(viewModel: viewModel, bookmarkViewModel: bookmarkViewModel, retry: retry))
    }
}
