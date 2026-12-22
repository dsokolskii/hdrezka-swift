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

struct MediaResumeCard: View {
    let media: Media
    let progress: Double
    let isBookmarked: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            MediaArtwork(
                url: media.coverURL,
                size: CGSize(width: 240, height: 360),
                layout: .resume
            )

            LinearGradient(
                colors: [.clear, .black.opacity(0.82)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Spacer()
                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.caption.weight(.semibold))
                            .padding(8)
                            .background(.ultraThinMaterial, in: Circle())
                            .accessibilityLabel("В закладках")
                    }
                }

                Spacer()

                Text(media.title)
                    .font(.headline.weight(.bold))
                    .lineLimit(2)

                if media.descriptionShort.isEmpty == false {
                    Text(media.descriptionShort)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }

                GeometryReader { proxy in
                    Capsule()
                        .fill(.white.opacity(0.25))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.accent)
                                .frame(width: proxy.size.width * min(max(progress, 0), 1))
                        }
                }
                .frame(height: 4)
                .accessibilityLabel("Просмотрено \(Int(min(max(progress, 0), 1) * 100)) процентов")
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .clipShape(.rect(cornerRadius: AppTheme.cardCorner))
        #if os(tvOS)
        .hoverEffect(.highlight)
        #endif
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

struct MediaArtwork: View {
    enum Layout: Equatable {
        case poster, resume, hero, detail
    }

    let url: URL?
    let size: CGSize
    let layout: Layout
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack {
            if layout == .poster {
                Color.white.opacity(0.08)
            }
            if let url {
                CacheAsyncImage(
                    url: url,
                    scale: displayScale,
                    targetSize: size,
                    session: RezkaURLSession.shared,
                    requestHeaders: ApiConstants.imageHeaders
                ) { phase in
                    switch phase {
                    case .success(let image):
                        artwork(platformImageView(image).resizable())
                    case .empty:
                        Color.clear
                            .overlay { if layout == .poster { ProgressView() } }
                    case .failure:
                        missingArtwork
                    }
                }
                .id(url)
            } else {
                missingArtwork
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func artwork(_ image: Image) -> some View {
        if layout == .poster {
            image.scaledToFill()
                .frame(width: size.width, height: size.height)
        } else {
            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height
                image.scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                    .blur(radius: layout == .resume ? 18 : 44, opaque: true)
                    .saturation(layout == .poster || layout == .resume ? 1 : 1.12)
                    .overlay {
                        LinearGradient(
                            colors: [.black.opacity(0.48), .black.opacity(0.18), .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                    }
                    .overlay(alignment: .trailing) {
                        if layout == .detail {
                            image.scaledToFit()
                                .clipShape(.rect(cornerRadius: AppTheme.cardCorner))
                                .frame(width: width * 0.29, height: height * 0.86)
                                .padding(.trailing, width * 0.055)
                        } else {
                            image.scaledToFit()
                                .frame(width: width * 0.42, height: height, alignment: .trailing)
                                .padding(.trailing, width * 0.06)
                                .mask {
                                    LinearGradient(colors: [.clear, .white], startPoint: .leading,
                                                   endPoint: UnitPoint(x: 0.52, y: 0.5))
                                }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var missingArtwork: some View {
        if layout == .poster {
            Image(systemName: "film")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
        }
    }
}

struct DetailHeader<Actions: View>: View {
    let coverURL: URL?
    let eyebrow: String
    let title: String
    let subtitle: String
    @ViewBuilder let actions: () -> Actions

    #if os(macOS)
    private let poster = CGSize(width: 188, height: 282)
    private let inset: CGFloat = 26
    private let height: CGFloat = 370
    #else
    private let poster = CGSize(width: 352, height: 528)
    private let inset: CGFloat = 48
    private let height: CGFloat = 620
    #endif

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: inset * 0.55) {
                SectionHeader(eyebrow: eyebrow, title: title, subtitle: subtitle)
                actions()
            }
            .padding(.vertical, inset)
            .containerRelativeFrame(.horizontal) { width, _ in
                (width - 2 * AppTheme.pagePadding) * (coverURL == nil ? 0.92 : 0.68)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppTheme.pagePadding)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .background {
            if let coverURL {
                MediaArtwork(url: coverURL, size: poster, layout: .detail)
                    .mask(LinearGradient(colors: [.white, .white.opacity(0.94), .clear],
                                         startPoint: .top, endPoint: .bottom))
                    .ignoresSafeArea(edges: [.top, .horizontal])
            } else {
                LinearGradient(colors: [AppTheme.backgroundBottom.opacity(0.35), AppTheme.backgroundBottom],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: [.top, .horizontal])
            }
        }
    }
}

struct MediaHero<Actions: View>: View {
    let coverURL: URL?
    let eyebrow: String
    let title: String
    let subtitle: String
    @ViewBuilder let actions: () -> Actions

    #if os(macOS)
    private let poster = CGSize(width: 180, height: 270)
    private let minimumHeight: CGFloat = 300
    private let inset: CGFloat = 26
    #else
    private let poster = CGSize(width: 320, height: 480)
    private let minimumHeight: CGFloat = 540
    private let inset: CGFloat = 48
    #endif

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: inset * 0.7) {
                SectionHeader(eyebrow: eyebrow, title: title, subtitle: subtitle)
                actions()
            }
            .padding(inset)
            .containerRelativeFrame(.horizontal) { width, _ in
                (width - 2 * AppTheme.pagePadding) * 0.62
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.16, green: 0.19, blue: 0.32),
                                        Color(red: 0.47, green: 0.38, blue: 0.54)],
                               startPoint: .bottomLeading, endPoint: .topTrailing)
                MediaArtwork(url: coverURL, size: poster, layout: .hero)
            }
            .clipShape(.rect(cornerRadius: AppTheme.cardCorner))
        }
    }
}
