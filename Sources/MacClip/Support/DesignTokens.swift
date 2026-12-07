import SwiftUI
import ClipCore

enum DesignTokens {
    static let panelWidth: CGFloat = 460
    static let panelHeight: CGFloat = 582
    static let dragBarHeight: CGFloat = 22
    static let panelCorner: CGFloat = 20
    static let rowCorner: CGFloat = 10
    static let hPadding: CGFloat = 12

    static let separatorOpacity: CGFloat = 0.18
    static let hairlineOpacity: CGFloat = 0.30

    static let titleFont = Font.system(size: 12, weight: .semibold)
    static let rowTitleFont = Font.system(size: 12.5, weight: .medium)
    static let metaFont = Font.system(size: 10.5)
    static let chipFont = Font.system(size: 10.5, weight: .medium)
    static let hintFont = Font.system(size: 10)

    static let accentText = Color.primary
    static let secondaryText = Color.secondary
}

enum KindStyle {
    static func color(for kind: ClipKind) -> Color {
        switch kind {
        case .text: return .blue
        case .image: return .purple
        case .files: return .orange
        }
    }
}