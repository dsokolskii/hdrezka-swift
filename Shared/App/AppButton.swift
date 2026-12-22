import SwiftUI

enum AppButtonKind {
    case primary
    case secondary
}

extension View {
    /// Единый пресет кнопок поверх системных стилей Liquid Glass.
    @ViewBuilder
    func appButton(
        _ kind: AppButtonKind = .secondary,
        size: ControlSize = .regular,
        shape: ButtonBorderShape = .capsule
    ) -> some View {
        let sized = controlSize(size).buttonBorderShape(shape)

        switch kind {
        case .primary:
            sized.buttonStyle(.glassProminent)
        case .secondary:
            sized.buttonStyle(.glass)
        }
    }
}
