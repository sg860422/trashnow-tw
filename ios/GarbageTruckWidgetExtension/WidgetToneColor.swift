import SwiftUI

extension CollectionTone {
    var widgetColor: Color {
        switch self {
        case .recycleFlat: return Color(red: 0.10, green: 0.62, blue: 0.38)
        case .recycleThreeD: return Color(red: 0.12, green: 0.48, blue: 0.88)
        case .recycleAll: return Color(red: 0.08, green: 0.58, blue: 0.56)
        case .generalOnly: return Color(red: 0.86, green: 0.56, blue: 0.05)
        case .restDay: return Color.secondary
        case .alertSuspended: return Color(red: 0.84, green: 0.22, blue: 0.22)
        }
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
