import SwiftUI

struct MediaItemViewView: View {
    static var coverSize: CGSize {
        #if os(macOS)
        CGSize(width: 150, height: 225)
        #else
        CGSize(width: 260, height: 390)
        #endif
    }

    let media: Media
    let isBookmarked: Bool

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: AppTheme.cardCorner, style: .continuous)
    }
    
    var body: some View {
        ZStack {
            MediaArtwork(url: media.coverURL, size: Self.coverSize, layout: .poster)

            LinearGradient(
                colors: [.clear, .black.opacity(0.15), .black.opacity(0.82)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: contentSpacing) {
                HStack {
                    if media.isSeries, let seriesInfo = media.seriesInfo, seriesInfo.isEmpty == false {
                        Text(seriesInfo)
                            .font(.system(size: badgeFontSize, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, badgePaddingHorizontal)
                            .padding(.vertical, badgePaddingVertical)
                            .background(.ultraThinMaterial, in: Capsule())
                    }

                    Spacer()

                    if isBookmarked {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: badgeFontSize, weight: .semibold))
                            .padding(badgePaddingHorizontal)
                            .background(.ultraThinMaterial, in: Circle())
                            .accessibilityLabel("В закладках")
                    }
                }

                Spacer()

                VStack(alignment: .leading, spacing: contentSpacing) {
                    Text(media.title)
                        .font(.system(size: titleFontSize, weight: .bold))
                        .lineLimit(3)

                    if media.descriptionShort.isEmpty == false {
                        Text(media.descriptionShort)
                            .font(.system(size: subtitleFontSize))
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
            .padding(contentPadding)
        }
        .clipShape(cardShape)
        #if os(tvOS)
        .hoverEffect(.highlight)
        #endif
    }

    private var titleFontSize: CGFloat {
        #if os(macOS)
        13
        #else
        23
        #endif
    }

    private var subtitleFontSize: CGFloat {
        #if os(macOS)
        11
        #else
        13
        #endif
    }

    private var badgeFontSize: CGFloat {
        #if os(macOS)
        10
        #else
        13
        #endif
    }

    private var badgePaddingHorizontal: CGFloat {
        #if os(macOS)
        5
        #else
        10
        #endif
    }

    private var badgePaddingVertical: CGFloat {
        #if os(macOS)
        5
        #else
        6
        #endif
    }

    private var contentSpacing: CGFloat {
        #if os(macOS)
        6
        #else
        8
        #endif
    }

    private var contentPadding: CGFloat {
        #if os(macOS)
        10
        #else
        16
        #endif
    }
}

struct MediaItemViewView_Previews: PreviewProvider {
    static var previews: some View {
        MediaContentView(viewModel: AppContainer.live.makeMediaContentViewModel())
    }
}
