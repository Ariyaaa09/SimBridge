import Foundation

/// SimBridge: which texts are advertising, for the Spam folder of Messages. Made for Iranian bulk SMS (which by rule
/// carries "لغو11") and English ones. When in doubt a text is NOT an ad: codes, money, orders, appointments, bills and
/// what a service says about itself never are, and somebody's own mobile number only with the opt-out line of bulk SMS.
public enum AdText {
    public static func isAd(_ body: String, from address: String) -> Bool {
        let t = fold(body)
        guard !t.isEmpty, !isUseful(t, body) else { return false }
        if matches(optOut, t) { return true }
        if isPersonal(address) { return false }
        return score(t) >= 3
    }

    /// Case, letter variants, half-spaces and Persian digits do not matter.
    static func fold(_ s: String) -> String { SearchText.fold(OTPExtractor.normalizeDigits(s)).lowercased() }

    /// An Iranian mobile number or a full foreign one: people write from those; adverts come from 1000…, 3000…, 021…
    /// lines and from names.
    static func isPersonal(_ address: String) -> Bool {
        guard !address.contains(where: \.isLetter) else { return false }
        let core = SearchText.numberCore(address)
        if core.count == 10 && core.hasPrefix("9") { return true }
        let digits = PhoneNumber.digits(address)
        return digits.hasPrefix("+") && !digits.hasPrefix("+98") && digits.count >= 9
    }

    /// Never an ad, whatever else it says.
    private static func isUseful(_ t: String, _ body: String) -> Bool {
        if matches(useful, t) { return true }
        guard OTPExtractor.extract(body) != nil else { return false }
        // "کد تخفیف: 12345" looks like a one-time code and is none, unless the text also speaks of signing in.
        return !matches(couponCode, t) || matches(signIn, t)
    }

    private static func score(_ t: String) -> Int {
        heavy.reduce(0) { $0 + (matches($1, t) ? 2 : 0) } + light.reduce(0) { $0 + (matches($1, t) ? 1 : 0) }
    }

    private static func matches(_ r: NSRegularExpression, _ t: String) -> Bool {
        r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
    }

    private static func rx(_ p: String) -> NSRegularExpression {
        // A pattern that does not compile matches nothing (and the tests say so).
        (try? NSRegularExpression(pattern: p)) ?? (try! NSRegularExpression(pattern: "(?!)"))
    }

    /// "لغو11", "لغو پیامک: 11", "لغو با ارسال 11", "لغو=off"; "reply stop".
    static let optOut = rx(#"لغو\s*(دریافت|ارسال|عضویت|اشتراک)?\s*(پیامک|پیام|تبلیغات)?\s*(با|:|=|-)?\s*(ارسال)?\s*(عدد|کد)?\s*[:=]?\s*(\d{1,3}(?!\d)|off\b)|\boff\s?11\b|(reply|text|send)\s+['"“]?stop\b|\bunsubscribe\b|\bopt[ -]?out\b"#)

    /// Letters are written folded (ا for آ, no half-space), as `fold` leaves them.
    static let useful = rx([
        // Money
        #"(مانده|موجودي|موجودی)\s*(حساب|کارت)?\s*[:：]?\s*[\d,.]{3,}"#, "موجودی حساب", "مانده حساب", "برداشت", "واریز", "انتقال وجه", "تراکنش", "پرداخت (شد|موفق|شما)", "رمز (پویا|دوم|عبور|یکبار)",
        // Orders and parcels
        "سفارش (شما|شماره)", "مرسوله", "بارنامه", "کد (رهگیری|پیگیری|مرسوله|تحویل)", "تحویل (شما|داده|گردید|شد)",
        // Appointments, tickets, bills, offices
        "نوبت", "(بلیت|بلیط|رزرو|پرواز|درخواست|ثبت نام|پرونده|شکایت|سرویس|اشتراک) شما", "قبض", "سررسید", "قسط (شما|وام|ماه)", "بدهی", "جریمه", "خلافی", "ابلاغ", r("ثنا"), "دادگاه", "دادسرا", "احضار", "امتحان", "ازمون", "نمره",
        // What an operator or a service says about itself
        "رو به اتمام", "به اتمام رسید", "اتمام (بسته|اعتبار|حجم)", "به پایان (رسید|می رسد|میرسد|خواهد)", "باقیمانده", "باقی مانده", "مصرف (شد|کرده|شده)", "(بسته|سرویس).{0,40}(فعال|غیرفعال) (شد|گردید)", "قطع (شد|خواهد)", "منقضی",
        // English
        #"\b(your (order|package|parcel|booking|appointment|reservation|flight|ticket|account)|tracking (number|code|id)|delivered|out for delivery|debited|credited|balance|invoice|payment (of|received|due)|overdue|verification)\b"#,
    ].joined(separator: "|"))

    /// The word alone, not a part of a longer one.
    private static func r(_ word: String) -> String { #"(?<!\p{L})"# + word + #"(?!\p{L})"# }

    static let couponCode = rx(#"(کد|رمز)\s*(تخفیف|هدیه|معرف)|\b(coupon|promo|discount|voucher)\b"#)
    static let signIn = rx(#"ورود|تایید|تائید|پویا|یکبار|یک بار|احراز|\b(otp|log ?in|sign ?in|verif\w*|one[ -]time)\b"#)

    static let heavy = [
        rx("تخفیف"), rx("جشنواره"), rx("(فروش|پیشنهاد|تخفیف) (ویژه|استثنایی|فوق العاده|شگفت)|شگفت انگیز"), rx("حراج"), rx("قرعه کشی|قرعهکشی"),
        rx("بلک فرایدی|جمعه سیاه|black friday"),
        rx(#"\d+\s*%\s*off|\bdiscounts?\b|\bpromo(tion)?\b|\bsale\b|\bcashback\b|\blimited[ -]time\b"#),
    ]
    static let light = [
        rx("رایگان"), rx("خرید"), rx("هدیه"), rx("جایزه|جوایز|برنده"), rx("فرصت|مهلت"), rx("همین (حالا|الان|امروز)|فقط امروز|فقط تا"), rx("اقساط"),
        rx("(ثبت نام|عضو|سفارش|کلیک|تماس|مراجعه|شرکت) (کن|بگیر|فرما)"), rx("بسته ?های|شارژ"), rx("وام|سرمایه گذاری|سود"), rx("مشاوره|فروشگاه|شعبه"),
        rx(#"\d+\s*(%|٪|درصد)|(%|٪)\s*\d+"#), rx(#"https?://|www\.|\b[a-z0-9-]+\.(ir|com|net|org|shop|app|link|co)\b"#),
        rx(#"\bfree\b"#), rx(#"\b(offer|deal|bonus|win|prize|gift)s?\b"#), rx(#"\b(shop|buy|order|call|click|visit) (now|here|today|us)\b"#),
    ]
}
