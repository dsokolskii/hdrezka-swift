import SwiftUI

enum AppTheme {
    static let backgroundBottom = Color(red: 0.018, green: 0.02, blue: 0.026)
    static let accent = Color(red: 0.02, green: 0.45, blue: 1.0)

    static var pagePadding: CGFloat {
        #if os(macOS)
        32
        #else
        72
        #endif
    }

    static var pageBodyTrailingReserve: CGFloat {
        pagePadding
    }

    static func pageBodyWidth(for availableWidth: CGFloat) -> CGFloat {
        max(0, availableWidth - pageBodyTrailingReserve)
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
        AppTheme.backgroundBottom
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
                .tracking(1.8)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(2)

            if let subtitle, subtitle.isEmpty == false {
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleSize: CGFloat {
        #if os(macOS)
        36
        #else
        52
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
