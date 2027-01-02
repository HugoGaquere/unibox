import SwiftUI
import UIKit

/// Colours from design/README.md.
enum Theme {
    static let canvas = color(0xFFFFFF, 0x000000)
    static let conversation = color(0xFFFFFF, 0x070708)
    static let incoming = color(0xEEEEF2, 0x2C2C2E)
    static let label = color(0x101115, 0xFAFAFA)
    static let secondary = color(0x65676E, 0xB5B5BC)
    static let rule = color(0xDEDEE3, 0x3C3C40)
    static let action = color(0x1062DE, 0x70B9FF)
    static let onAction = color(0xFFFFFF, 0x081B31)
    static let onBadge = color(0xFFFFFF, 0x0B1520)
    static let destructive = color(0xBD2339, 0xFF8E97)
    static let warningText = color(0x884400, 0xFFD092)
    static let match = color(0xFFE5A0, 0xFFE5A0)
    static let matchText = color(0x402610, 0x402610)
    static let warningFill = color(0xFFF0D9, 0x432F20)

    static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Date {
    /// "Today, 9:41", "Yesterday, 9:41" or "Friday 2 January, 9:41".
    var dayAndTime: String {
        let time = formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(self) { return "Today, \(time)" }
        if Calendar.current.isDateInYesterday(self) { return "Yesterday, \(time)" }
        let isThisYear = Calendar.current.isDate(self, equalTo: .now, toGranularity: .year)
        let day = formatted(isThisYear ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.day().month(.wide).year())
        return "\(day), \(time)"
    }
}

extension Network {
    var color: Color {
        switch self {
        case .whatsapp: Theme.color(0x08754C, 0x70DCAB)
        case .instagram: Theme.color(0xAF3066, 0xFF99C3)
        case .messenger: Theme.color(0x3859C4, 0xA9BCFF)
        case .telegram: Theme.color(0x0B6A94, 0x7FD0F5)
        case .signal: Theme.color(0x4A45B8, 0xBDB8FF)
        case .matrix: Theme.secondary
        }
    }
}

/// A round picture, or initials when there is none.
struct Avatar: View {
    let name: String
    let media: Media?
    var tint: Color = Theme.secondary
    let size: CGFloat

    var body: some View {
        RemoteImage(media: media, size: 192) {
            Text(initials)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(tint.opacity(0.15))
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }

    private var initials: String {
        String(name.split(separator: " ").prefix(2).compactMap(\.first)).uppercased()
    }
}

/// The app's bird, on sign-in and first sync.
struct PipLogo: View {
    var body: some View {
        Image("Pip")
            .resizable()
            .frame(width: 94, height: 94)
            .clipShape(.rect(cornerRadius: 21, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// An amber message about something that needs the user's attention.
struct WarningCard: View {
    let title: String
    let detail: String
    var opensMore = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote)
            }
            Spacer(minLength: 0)
            if opensMore { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).frame(maxHeight: .infinity) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Theme.warningText)
        .padding(14)
        .background(Theme.warningFill, in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}
