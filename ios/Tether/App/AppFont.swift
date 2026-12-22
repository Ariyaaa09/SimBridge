import SwiftUI
import UIKit

/// The iPhone's own typeface (San Francisco, SF Arabic for Persian) and the system's own bars, as in Apple's apps.
enum AppFont {
    static func ui(_ size: CGFloat) -> UIFont { .systemFont(ofSize: size) }
}

extension Font {
    /// A system text style.
    static func v(_ style: Font.TextStyle) -> Font { .system(style) }
}

/// SimBridge: numbers and dates as a Persian reader expects them: Persian digits and the Persian (Solar Hijri) calendar.
/// Phone numbers, codes and the version are plain strings and are not touched.
enum Fa {
    static var locale: Locale { AppLang.current.locale }
    static var calendar: Calendar {
        var c = Calendar(identifier: AppLang.isFa ? .persian : .gregorian); c.locale = locale; return c
    }

    /// Like `Date.formatted(date:time:)`, in Persian.
    static func style(date: Date.FormatStyle.DateStyle? = nil, time: Date.FormatStyle.TimeStyle? = nil) -> Date.FormatStyle {
        Date.FormatStyle(date: date, time: time, locale: locale, calendar: calendar)
    }

    /// Like `.dateTime`, in Persian: add the fields (`.day().month(.abbreviated)`).
    static var dateTime: Date.FormatStyle { Date.FormatStyle(locale: locale, calendar: calendar) }

    /// A call or recording duration (`m:ss`) in Persian digits.
    static func duration(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond).locale(locale))
    }

    /// An integer in Persian digits.
    static func number(_ n: Int) -> String { n.formatted(.number.locale(locale)) }
}
