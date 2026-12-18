import SwiftUI
import UIKit

/// WCAG 2.1 AA/AAA & Apple HIG compliant adaptive color system.
/// Keeps dark-mode text luminous (>= 7:1 on #1C1C1E elevated sheets, >= 5:1 on tinted cards)
/// while separating solid button fills so white foreground text never loses contrast.
enum TrashNowTheme {
    static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    // MARK: - Text Hierarchy

    /// High-legibility secondary text (Light #48484E -> 9.1:1 on white; Dark #D1D1D6 -> 11.2:1 on #1C1C1E).
    static let secondaryText = adaptive(
        light: UIColor(red: 0.282, green: 0.282, blue: 0.306, alpha: 1),
        dark: UIColor(red: 0.820, green: 0.820, blue: 0.839, alpha: 1)
    )

    /// Subtle metadata / separator text that remains comfortably legible in Dark Mode (never .tertiary).
    static let subtleText = adaptive(
        light: UIColor(red: 0.431, green: 0.431, blue: 0.451, alpha: 1),
        dark: UIColor(red: 0.682, green: 0.682, blue: 0.698, alpha: 1)
    )

    // MARK: - Brand & Semantic Foregrounds (for text/icons on surface or soft tint)

    /// Primary brand emerald for text & icons (Light #0E7A48 5.4:1; Dark #4ADE80 9.8:1).
    static let accentForeground = adaptive(
        light: UIColor(red: 0.055, green: 0.478, blue: 0.282, alpha: 1),
        dark: UIColor(red: 0.290, green: 0.871, blue: 0.502, alpha: 1)
    )

    /// Solid emerald fill designed specifically for crisp white text on top (5.2:1 in both modes).
    static let accentSolidFill = Color(red: 0.078, green: 0.490, blue: 0.294)

    static let accentSoftFill = adaptive(
        light: UIColor(red: 0.055, green: 0.478, blue: 0.282, alpha: 0.11),
        dark: UIColor(red: 0.290, green: 0.871, blue: 0.502, alpha: 0.18)
    )

    static let accentBorder = adaptive(
        light: UIColor(red: 0.055, green: 0.478, blue: 0.282, alpha: 0.30),
        dark: UIColor(red: 0.290, green: 0.871, blue: 0.502, alpha: 0.42)
    )

    /// Urgent rescue stop orange for text & icons (Light #B54300 5.6:1; Dark #FFA847 8.9:1).
    static let rescueForeground = adaptive(
        light: UIColor(red: 0.710, green: 0.263, blue: 0.000, alpha: 1),
        dark: UIColor(red: 1.000, green: 0.659, blue: 0.278, alpha: 1)
    )

    /// Solid burnt-orange fill for crisp white text on rescue pills & map pins (4.9:1 vs white).
    static let rescueSolidFill = Color(red: 0.761, green: 0.286, blue: 0.000)

    static let rescueSoftFill = adaptive(
        light: UIColor(red: 0.761, green: 0.286, blue: 0.000, alpha: 0.11),
        dark: UIColor(red: 1.000, green: 0.659, blue: 0.278, alpha: 0.18)
    )

    static let rescueBorder = adaptive(
        light: UIColor(red: 0.761, green: 0.286, blue: 0.000, alpha: 0.35),
        dark: UIColor(red: 1.000, green: 0.659, blue: 0.278, alpha: 0.48)
    )

    /// Solid amber-orange fill for favorite map pins (4.6:1 vs white).
    static let favoriteSolidFill = Color(red: 0.722, green: 0.357, blue: 0.000)

    /// Favorite star & amber warning foreground.
    static let warningForeground = adaptive(
        light: UIColor(red: 0.604, green: 0.337, blue: 0.000, alpha: 1),
        dark: UIColor(red: 1.000, green: 0.788, blue: 0.302, alpha: 1)
    )

    /// Destructive / stop-action red foreground (Light #C42222 5.8:1; Dark #FF8585 7.4:1).
    static let destructiveForeground = adaptive(
        light: UIColor(red: 0.769, green: 0.133, blue: 0.133, alpha: 1),
        dark: UIColor(red: 1.000, green: 0.522, blue: 0.522, alpha: 1)
    )

    static let destructiveSoftFill = adaptive(
        light: UIColor(red: 0.769, green: 0.133, blue: 0.133, alpha: 0.11),
        dark: UIColor(red: 1.000, green: 0.522, blue: 0.522, alpha: 0.18)
    )

    static let destructiveBorder = adaptive(
        light: UIColor(red: 0.769, green: 0.133, blue: 0.133, alpha: 0.28),
        dark: UIColor(red: 1.000, green: 0.522, blue: 0.522, alpha: 0.42)
    )

    /// Info blue foreground for notice banners.
    static let infoForeground = adaptive(
        light: UIColor(red: 0.071, green: 0.369, blue: 0.761, alpha: 1),
        dark: UIColor(red: 0.431, green: 0.702, blue: 1.000, alpha: 1)
    )

    // MARK: - Elevated Card & Control Surfaces

    /// Secondary interactive surface with clear contrast on dark elevated sheets (#2C2C30 on #1C1C1E).
    static let controlSurface = adaptive(
        light: UIColor(red: 0.945, green: 0.949, blue: 0.961, alpha: 1),
        dark: UIColor(red: 0.173, green: 0.173, blue: 0.188, alpha: 1)
    )

    /// Subtle edge definition so dark cards, chips, and buttons remain visually separated.
    static let controlBorder = adaptive(
        light: UIColor(white: 0.0, alpha: 0.08),
        dark: UIColor(white: 1.0, alpha: 0.16)
    )

    /// Neutral pill background for schedule status tags.
    static let neutralPillFill = adaptive(
        light: UIColor(white: 0.0, alpha: 0.07),
        dark: UIColor(white: 1.0, alpha: 0.13)
    )
}

extension CollectionTone {
    var primaryColor: Color {
        switch self {
        case .recycleFlat:
            return TrashNowTheme.accentForeground
        case .recycleThreeD:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.071, green: 0.369, blue: 0.761, alpha: 1),
                dark: UIColor(red: 0.431, green: 0.702, blue: 1.000, alpha: 1)
            )
        case .recycleAll:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.043, green: 0.447, blue: 0.431, alpha: 1),
                dark: UIColor(red: 0.243, green: 0.894, blue: 0.808, alpha: 1)
            )
        case .generalOnly:
            return TrashNowTheme.warningForeground
        case .restDay:
            return TrashNowTheme.secondaryText
        case .alertSuspended:
            return TrashNowTheme.destructiveForeground
        }
    }

    var softBackground: Color {
        switch self {
        case .recycleFlat:
            return TrashNowTheme.accentSoftFill
        case .recycleThreeD:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.071, green: 0.369, blue: 0.761, alpha: 0.10),
                dark: UIColor(red: 0.431, green: 0.702, blue: 1.000, alpha: 0.17)
            )
        case .recycleAll:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.043, green: 0.447, blue: 0.431, alpha: 0.10),
                dark: UIColor(red: 0.243, green: 0.894, blue: 0.808, alpha: 0.16)
            )
        case .generalOnly:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.604, green: 0.337, blue: 0.000, alpha: 0.10),
                dark: UIColor(red: 1.000, green: 0.788, blue: 0.302, alpha: 0.16)
            )
        case .restDay:
            return TrashNowTheme.controlSurface
        case .alertSuspended:
            return TrashNowTheme.destructiveSoftFill
        }
    }

    var borderColor: Color {
        switch self {
        case .recycleFlat:
            return TrashNowTheme.accentBorder
        case .recycleThreeD:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.071, green: 0.369, blue: 0.761, alpha: 0.28),
                dark: UIColor(red: 0.431, green: 0.702, blue: 1.000, alpha: 0.40)
            )
        case .recycleAll:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.043, green: 0.447, blue: 0.431, alpha: 0.28),
                dark: UIColor(red: 0.243, green: 0.894, blue: 0.808, alpha: 0.38)
            )
        case .generalOnly:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.604, green: 0.337, blue: 0.000, alpha: 0.28),
                dark: UIColor(red: 1.000, green: 0.788, blue: 0.302, alpha: 0.40)
            )
        case .restDay:
            return TrashNowTheme.controlBorder
        case .alertSuspended:
            return TrashNowTheme.destructiveBorder
        }
    }

    var sfSymbol: String {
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

extension RecycleBucket {
    var tintColor: Color {
        switch self {
        case .flat:
            return CollectionTone.recycleFlat.primaryColor
        case .threeD:
            return CollectionTone.recycleThreeD.primaryColor
        case .other:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.482, green: 0.173, blue: 0.749, alpha: 1),
                dark: UIColor(red: 0.839, green: 0.608, blue: 1.000, alpha: 1)
            )
        case .general:
            return CollectionTone.generalOnly.primaryColor
        case .foodWaste:
            return TrashNowTheme.adaptive(
                light: UIColor(red: 0.471, green: 0.282, blue: 0.118, alpha: 1),
                dark: UIColor(red: 0.875, green: 0.710, blue: 0.537, alpha: 1)
            )
        }
    }
}
