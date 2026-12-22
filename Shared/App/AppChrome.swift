import SwiftUI

enum AppTheme {
    static let backgroundBottom = Color(red: 0.085, green: 0.092, blue: 0.12)
    static let accent = Color(red: 0.02, green: 0.45, blue: 1.0)

    static var pagePadding: CGFloat {
        #if os(macOS)
        32
        #else
        72
        #endif
    }

    static var gridSpacing: CGFloat {
        #if os(macOS)
        22
        #else
        34
        #endif
    }

    static var cardCorner: CGFloat {
        #if os(macOS)
        16
        #else
        26
        #endif
    }
}

struct ScreenBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.24, green: 0.29, blue: 0.37), AppTheme.backgroundBottom],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

struct SectionHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(eyebrow.uppercased())
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.82))

            Text(title)
                .font(.system(size: titleSize, weight: .heavy))
                .minimumScaleFactor(0.72)
                .foregroundStyle(.white)
                .lineLimit(2)

            if let subtitle, subtitle.isEmpty == false {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleSize: CGFloat {
        #if os(macOS)
        40
        #else
        72
        #endif
    }
}

struct LoadingPanel: View {
    var body: some View {
        ProgressView()
            .controlSize(.large)
            .tint(.white)
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .appSurface(cornerRadius: 22)
    }
}

struct AppPanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(34)
            .appSurface(cornerRadius: 30)
    }
}

extension View {
    func screenBackground() -> some View {
        background(ScreenBackground())
    }

    /// Фон контентных панелей: системный материал, без стекла и обводок.
    func appSurface(cornerRadius: CGFloat) -> some View {
        background(.regularMaterial, in: .rect(cornerRadius: cornerRadius))
    }
}

extension Category {
    var sidebarSystemImage: String {
        switch self {
        case .films:
            "film.stack"
        case .series:
            "play.tv"
        case .cartoons:
            "theatermasks"
        case .animation:
            "sparkles.tv"
        case .general:
            "house"
        case .new:
            "sparkles"
        case .search:
            "magnifyingglass"
        case .none:
            "square.stack"
        case .announce:
            "megaphone"
        case .collections:
            "square.stack.3d.up"
        case .loadMore:
            "ellipsis.circle"
        }
    }
}
