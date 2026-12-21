#if os(macOS)
import AppKit
import SwiftUI

struct PlatformAppView: View {
    private enum SidebarDestination: Hashable {
        case home
        case search
        case bookmarks
        case downloads
        case settings
        case category(Category)
    }

    @Environment(AppContainer.self) private var container
    @Environment(AuthorizationViewModel.self) private var authorizationViewModel

    @State private var viewModel: ContentViewModel
    @State private var selectedSidebarDestination: SidebarDestination?
    @State private var navigationPath = NavigationPath()
    @StateObject private var playbackCoordinator = MacPlaybackCoordinator()
    @StateObject private var downloadCoordinator = MacMediaDownloadCoordinator()

    init(viewModel: ContentViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        Group {
            if authorizationViewModel.isAuthenticated {
                authorizedContent
                    .id(authorizationViewModel.sessionID)
            } else {
                MacAuthorizationView()
            }
        }
        .preferredColorScheme(.dark)
        .onFirstAppear {
            Task {
                await ContinueWatchingHistorySync.refreshFromStoredHistory()
            }
        }
    }

    private var authorizedContent: some View {
        NavigationSplitView(
            sidebar: { sidebar },
            detail: {
                NavigationStack(path: $navigationPath) {
                    detailContent
                    .navigationTitle(detailTitle)
                    .navigationDestination(for: Media.self) { media in
                        MacDetailedMediaItemView(
                            viewModel: DetailedMediaItemViewModel(media: media),
                            bookmarkViewModel: MediaBookmarksViewModel.shared
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .screenBackground()
            }
        )
        .environmentObject(playbackCoordinator)
        .environmentObject(downloadCoordinator)
        .frame(minWidth: 960, maxWidth: .infinity, minHeight: 600, maxHeight: .infinity)
        .screenBackground()
        .onFirstAppear {
            syncSidebarSelection()
            refreshTask()
        }
        .onChange(of: viewModel.categories) { _, _ in
            syncSidebarSelection()
        }
    }

    @ViewBuilder
    private var sidebar: some View {
        List(selection: $selectedSidebarDestination) {
            Section("Медиатека") {
                sidebarRow(.home, title: "Главная", systemImage: "house.fill")
                sidebarRow(.search, title: "Поиск", systemImage: "magnifyingglass")
                sidebarRow(.bookmarks, title: "Закладки", systemImage: "bookmark.fill")
                sidebarRow(.downloads, title: "Загрузки", systemImage: "arrow.down.circle.fill")
            }

            Section("Категории") {
                ForEach(tabCategories, id: \.type) { category in
                    sidebarRow(
                        .category(category.type),
                        title: category.name,
                        systemImage: category.type.sidebarSystemImage
                    )
                }
            }

            Section("Система") {
                sidebarRow(.settings, title: "Настройки", systemImage: "slider.horizontal.3")
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 200, ideal: 232, max: 280)
        .safeAreaInset(edge: .bottom) {
            ProfileIdentityView(
                userProfile: viewModel.userProfile,
                fallbackDisplayName: authorizationViewModel.fallbackProfileName
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.regularMaterial)
        }
    }

    private func sidebarRow(
        _ destination: SidebarDestination,
        title: String,
        systemImage: String
    ) -> some View {
        Label(title, systemImage: systemImage)
            .tag(destination)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selectedSidebarDestination {
        case .home:
            MacHomeView(viewModel: container.makeMediaHomeViewModel())
                .id(SidebarDestination.home)
        case .search:
            MacMediaSearchView(viewModel: container.makeSearchViewModel())
                .id(SidebarDestination.search)
        case .bookmarks:
            MediaBookmarksView()
                .id(SidebarDestination.bookmarks)
        case .downloads:
            MacDownloadsView()
                .id(SidebarDestination.downloads)
        case .settings:
            MacSettingsView(onMirrorChanged: handleMirrorChanged)
                .id(SidebarDestination.settings)
        case .category(let type):
            if let category = tabCategories.first(where: { $0.type == type }) {
                MacMediaContentView(
                    viewModel: container.makeMediaContentViewModel(
                        category: category.type,
                        filters: category.filters,
                        genres: category.genres
                    ),
                    pageTitle: category.name
                )
                .id(type)
            } else {
                EmptyPlaceholderView(text: "Категория недоступна", image: Image(systemName: "square.stack"))
            }
        case nil:
            EmptyPlaceholderView(text: "Каталог загружается", image: Image(systemName: "sparkles.tv"))
        }
    }

    private var detailTitle: String {
        switch selectedSidebarDestination {
        case .home: "Главная"
        case .search: "Поиск"
        case .bookmarks: "Закладки"
        case .downloads: "Загрузки"
        case .settings: "Настройки"
        case .category(let type): tabCategories.first(where: { $0.type == type })?.name ?? "Каталог"
        case nil: "Каталог"
        }
    }

    private var tabCategories: [CategoryList] {
        viewModel.categories.filter { $0.type != .search && $0.type != .general }
    }

    @ViewBuilder
    private var overlayView: some View {
        switch viewModel.phase {
        case .fetching:
            LoadingPanel()
        case .fetchingNextPage:
            EmptyView()
        case .success(let navigation) where navigation.categories.isEmpty:
            EmptyPlaceholderView(text: "Нет категорий", image: nil)
        case .failure(let error):
            RetryView(text: error.localizedDescription, retryAction: refreshTask)
        default:
            EmptyView()
        }
    }

    private func selectSidebar(_ destination: SidebarDestination) {
        navigationPath = NavigationPath()
        selectedSidebarDestination = destination
    }

    private func syncSidebarSelection() {
        let validCategoryTypes = Set(tabCategories.map(\.type))

        switch selectedSidebarDestination {
        case .category(let type) where validCategoryTypes.contains(type):
            return
        case .home, .search, .bookmarks, .downloads, .settings:
            return
        default:
            selectedSidebarDestination = .home
        }
    }

    private func refreshTask() {
        Task {
            await viewModel.load()
        }
    }

    private func handleMirrorChanged() {
        selectSidebar(.home)
        refreshTask()
    }
}

private struct MacAuthorizationView: View {
    @Environment(AuthorizationViewModel.self) private var authorizationViewModel

    @State private var email = ""
    @State private var password = ""

    var body: some View {
        ZStack {
            ScreenBackground()

            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    Image(systemName: "tv.fill")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(.white)

                    Text(ConstantsApi.host)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("Авторизация нужна, чтобы открыть каталог и продолжить просмотр на Mac.")
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 16) {
                    TextField("Email", text: $email)
                        .autocorrectionDisabled()
                        .textFieldStyle(RoundedBorderTextFieldStyle())

                    SecureField("Пароль", text: $password)
                        .textFieldStyle(RoundedBorderTextFieldStyle())

                    if let errorMessage = authorizationViewModel.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red.opacity(0.9))
                    }

                    Button(action: login) {
                        HStack {
                            if authorizationViewModel.isLoading {
                                ProgressView()
                                    .controlSize(.small)
                            }

                            Text(authorizationViewModel.isLoading ? "Входим..." : "Войти")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .appButton(.primary, size: .large)
                    .disabled(authorizationViewModel.isLoading)
                }
                .padding(24)
                .appSurface(cornerRadius: 22)
                .frame(maxWidth: 420)
            }
            .padding(32)
        }
    }

    private func login() {
        Task {
            await authorizationViewModel.login(email: email, password: password)
            if authorizationViewModel.isAuthenticated {
                password = ""
            }
        }
    }
}

private struct MacSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthorizationViewModel.self) private var authorizationViewModel

    let onMirrorChanged: () -> Void

    @State private var mirror = ConstantsApi.host
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section {
                TextField("Зеркало", text: $mirror, prompt: Text(ConstantsApi.defaultHost))
                    .autocorrectionDisabled()
                    .help("Адрес активного зеркала HDRezka. По умолчанию: \(ConstantsApi.defaultHost)")

                HStack(spacing: 10) {
                    Button("Сохранить", action: saveMirror)
                        .appButton(.primary)

                    Button("Сбросить", action: resetMirror)
                        .appButton()
                }

                if let statusMessage {
                    Text(statusMessage)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Зеркало")
            } footer: {
                Text("Адрес активного зеркала HDRezka. По умолчанию: \(ConstantsApi.defaultHost).")
            }

            Section {
                Button(role: .destructive) {
                    authorizationViewModel.logout()
                    dismiss()
                } label: {
                    Label("Выйти", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .appButton()
            } header: {
                Text("Аккаунт")
            } footer: {
                Text("Смена профиля и выход из текущей сессии.")
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 620, alignment: .leading)
        .padding(.horizontal, 36)
        .padding(.vertical, 34)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .screenBackground()
    }

    private func saveMirror() {
        guard let normalizedHost = ConstantsApi.normalizedHost(from: mirror) else {
            statusMessage = "Введите корректный домен зеркала"
            return
        }

        let previousHost = ConstantsApi.host
        ConstantsApi.setHost(normalizedHost)
        mirror = normalizedHost

        if previousHost != normalizedHost {
            statusMessage = "Зеркало сохранено"
            onMirrorChanged()
        } else {
            statusMessage = "Это зеркало уже используется"
        }
    }

    private func resetMirror() {
        let previousHost = ConstantsApi.host
        ConstantsApi.resetHost()
        mirror = ConstantsApi.defaultHost

        if previousHost != ConstantsApi.defaultHost {
            statusMessage = "Зеркало сброшено"
            onMirrorChanged()
        } else {
            statusMessage = "Используется зеркало по умолчанию"
        }
    }
}

final class MacPlaybackSession: ObservableObject, Identifiable {
    let id = UUID()
    let viewModel: DetailedMediaItemViewModel
    @Published var startTime: Double

    init(viewModel: DetailedMediaItemViewModel, startTime: Double) {
        self.viewModel = viewModel
        self.startTime = startTime
    }
}

@MainActor
final class MacPlaybackCoordinator: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var session: MacPlaybackSession?
    private var windowController: NSWindowController?

    func present(viewModel: DetailedMediaItemViewModel, startTime: Double) {
        session = MacPlaybackSession(viewModel: viewModel, startTime: startTime)

        if let window = windowController?.window {
            configureTitle(of: window, for: viewModel)
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = makePlayerWindow(for: viewModel)
        let controller = NSWindowController(window: window)
        windowController = controller
        controller.showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func dismiss() {
        let activeViewModel = session?.viewModel
        session = nil
        activeViewModel?.refreshPlaybackState()

        let controller = windowController
        windowController = nil
        controller?.window?.delegate = nil
        controller?.close()
    }

    func windowWillClose(_ notification: Notification) {
        session?.viewModel.refreshPlaybackState()
        session = nil
        windowController = nil
    }

    private func makePlayerWindow(for viewModel: DetailedMediaItemViewModel) -> NSWindow {
        let activeScreen = NSApp.keyWindow?.screen ?? NSScreen.main
        let visibleFrame = activeScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = min(1280, visibleFrame.width * 0.86)
        let height = min(800, visibleFrame.height * 0.82)
        let frame = NSRect(
            x: visibleFrame.midX - width / 2,
            y: visibleFrame.midY - height / 2,
            width: width,
            height: height
        )

        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.delegate = self
        window.contentMinSize = NSSize(width: 720, height: 405)
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.contentViewController = NSHostingController(
            rootView: MacPlaybackWindowContent(coordinator: self)
                .preferredColorScheme(.dark)
        )
        configureTitle(of: window, for: viewModel)
        return window
    }

    private func configureTitle(of window: NSWindow, for viewModel: DetailedMediaItemViewModel) {
        let title = viewModel.title.isEmpty ? viewModel.media.title : viewModel.title
        window.title = title.isEmpty ? "Плеер" : title
    }
}

private struct MacPlaybackWindowContent: View {
    @ObservedObject var coordinator: MacPlaybackCoordinator

    @ViewBuilder
    var body: some View {
        if let session = coordinator.session {
            MacPlaybackSessionView(coordinator: coordinator, session: session)
                .id(session.id)
        } else {
            Color.black
        }
    }
}

private struct MacPlaybackSessionView: View {
    @ObservedObject var coordinator: MacPlaybackCoordinator
    @ObservedObject var session: MacPlaybackSession

    var body: some View {
        PlaybackPlayerView(
            viewModel: session.viewModel,
            isPresented: Binding(
                get: { coordinator.session != nil },
                set: { isPresented in
                    if isPresented == false {
                        coordinator.dismiss()
                    }
                }
            ),
            playerStartTime: $session.startTime
        )
        .frame(minWidth: 720, minHeight: 405)
        .background(.black)
    }
}
#endif
