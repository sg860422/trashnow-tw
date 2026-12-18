import SwiftUI
import UIKit

enum WidgetTheme {
    static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    static let secondaryText = adaptive(
        light: UIColor(red: 0.282, green: 0.282, blue: 0.306, alpha: 1),
        dark: UIColor(red: 0.820, green: 0.820, blue: 0.839, alpha: 1)
    )

    static let accentForeground = adaptive(
        light: UIColor(red: 0.055, green: 0.478, blue: 0.282, alpha: 1),
        dark: UIColor(red: 0.290, green: 0.871, blue: 0.502, alpha: 1)
    )

    static let warningForeground = adaptive(
        light: UIColor(red: 0.604, green: 0.337, blue: 0.000, alpha: 1),
        dark: UIColor(red: 1.000, green: 0.788, blue: 0.302, alpha: 1)
    )

    static let foodWasteForeground = adaptive(
        light: UIColor(red: 0.471, green: 0.282, blue: 0.118, alpha: 1),
        dark: UIColor(red: 0.875, green: 0.710, blue: 0.537, alpha: 1)
    )

    /// High-contrast subtle text for pitch-black Dynamic Island regions.
    static let islandSecondaryText = Color.white.opacity(0.84)
    static let islandGreen = Color(red: 0.290, green: 0.871, blue: 0.502)
}

extension CollectionTone {
    var widgetColor: Color {
        switch self {
        case .recycleFlat:
            return WidgetTheme.accentForeground
        case .recycleThreeD:
            return WidgetTheme.adaptive(
                light: UIColor(red: 0.071, green: 0.369, blue: 0.761, alpha: 1),
                dark: UIColor(red: 0.431, green: 0.702, blue: 1.000, alpha: 1)
            )
        case .recycleAll:
            return WidgetTheme.adaptive(
                light: UIColor(red: 0.043, green: 0.447, blue: 0.431, alpha: 1),
                dark: UIColor(red: 0.243, green: 0.894, blue: 0.808, alpha: 1)
            )
        case .generalOnly:
            return WidgetTheme.warningForeground
        case .restDay:
            return WidgetTheme.secondaryText
        case .alertSuspended:
            return WidgetTheme.adaptive(
                light: UIColor(red: 0.769, green: 0.133, blue: 0.133, alpha: 1),
                dark: UIColor(red: 1.000, green: 0.522, blue: 0.522, alpha: 1)
            )
        }
    }

    var widgetSoftBackground: Color {
        widgetColor.opacity(0.16)
    }

    var widgetSymbol: String {
        switch self {
        case .recycleFlat: return "doc.on.doc.fill"
        case .recycleThreeD: return "shippingbox.fill"
        case .recycleAll: return "arrow.3.trianglepath"
        case .generalOnly: return "trash.fill"
        case .restDay: return "moon.zzz.fill"
        case .alertSuspended: return "exclamationmark.triangle.fill"
        }
    }
}
