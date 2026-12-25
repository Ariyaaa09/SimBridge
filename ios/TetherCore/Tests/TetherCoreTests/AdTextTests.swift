import XCTest
@testable import TetherCore

/// Made-up texts in the shape of real ones. A useful text called an ad is the worse mistake: the first list is long.
final class AdTextTests: XCTestCase {
    private func check(_ list: [(String, String)], _ want: Bool, file: StaticString = #filePath, line: UInt = #line) {
        for (from, body) in list { XCTAssertEqual(AdText.isAd(body, from: from), want, "\(from): \(body)", file: file, line: line) }
    }

    func testUsefulTextsStay() {
        check([
            // Codes
            ("Digikala", "کد ورود شما: 482913\nلغو11"), ("+9830001234", "رمز پویا: ۸۲۷۱۶۳\nمبلغ: ۱,۲۵۰,۰۰۰ ریال"),
            ("Google", "G-7741 is your Google verification code."), ("Shop", "کد تخفیف شما فعال شد. کد تایید ورود: 48291"),
            // Money
            ("Bank", "برداشت: 500,000 ریال\nمانده: 12,300,000"), ("BankMelli", "واریز به حساب شما 2,000,000 ریال"), ("9000", "Your account was debited 20 USD. Balance: 120"),
            // Orders, appointments, bills, offices
            ("Digikala", "سفارش شما ارسال شد. رهگیری: https://dgkl.ir/a1 خرید بعدی با ارسال رایگان"), ("+98300045", "یادآوری نوبت دکتر فردا ساعت ۱۰\nلغو11"),
            ("Post", "مرسوله شما تحویل پستچی شد"), ("Tavanir", "قبض برق شما صادر شد. مهلت پرداخت ۵ دی"), ("Adliran", "ابلاغیه جدید در سامانه ثنا دارید"),
            ("Rahvar", "جریمه جدید برای خودروی شما ثبت شد"), ("School", "برنامه امتحان ریاضی شنبه است. لغو11"),
            // An operator about its own service
            ("+989999999000", "مشترک گرامی\nحجم بسته مکالمه برون شبکه ترکیبی مکالمه-پیامک رو به اتمام است. خرید بسته: www.samantel.ir"),
            ("Irancell", "80 درصد از بسته اینترنت شما مصرف شده است. خرید بسته جدید با تخفیف: *555#"),
            ("HAMTA", "شناسه(IMEI) زیر در سامانه همتا ثبت نشده و ازاین تاریخ سرویس نخواهدگرفت"),
            ("Speedtest", "Welcome to your free travel eSIM from Speedtest Travel! Set it up: https://speedtest.net/travel"),
            // People, also when they speak of shopping
            ("+989121234567", "سلام، دیجی کالا جشنواره تخفیف داره، ۵۰٪ ارزون شده، بیا خرید کنیم"), ("+989121234567", "لغو شد، نمیام"), ("+15550100", "There is a sale at the shop, 50% off, buy now!"),
            ("Mom", "نمیخواد پسر"), ("Shop", ""), ("Shop", "سلام"),
        ], false)
    }

    func testAdsAreFound() {
        check([
            ("SamanTel", "🧡 جمعه‌های نارنجی سامانتل 🧡\nاین جمعه، بسته‌های اینترنت و مکالمه را با ۴۰٪ تخفیف بخرید"),
            ("+983000123456", "افتتاح شعبه جدید رستوران باران\nلغو11"), ("50001234", "کلاس زبان ترم زمستان، ثبت نام: 02188776655 لغو ۱۱"),
            ("+9810001234", "مشاوره مهاجرت با ما تماس بگیرید. لغو با ارسال 11"), ("2000123", "آرایشگاه گلها لغو پیامک:11"), ("+989121234567", "فروش ویژه مبل، لغو11"),
            ("Shop", "حراج پایان فصل! تا ۷۰٪ تخفیف، ارسال رایگان: https://shop.ir"), ("Digistyle", "کد تخفیف ۵۰ هزار تومانی: 48291\nهمین امروز خرید کنید"),
            ("Irancell", "در قرعه کشی بزرگ شرکت کنید و برنده خودرو شوید"), ("Store", "Black Friday sale: 50% off everything. Shop now at store.com"), ("Gym", "Join today. Reply STOP to opt out"),
            // Arabic letter forms, as many senders type them
            ("Shop", "جشنواره تخفيف يلدا، خريد كنيد"),
        ], true)
    }

    func testPatternsCompile() {
        XCTAssertTrue(AdText.isAd("لغو11", from: "3000"), "the opt-out pattern works")
        for r in AdText.heavy + AdText.light + [AdText.optOut, AdText.useful, AdText.couponCode, AdText.signIn] { XCTAssertNotEqual(r.pattern, "(?!)") }
    }

    func testWhoWritesFromAMobileNumber() {
        XCTAssertTrue(AdText.isPersonal("+989121234567")); XCTAssertTrue(AdText.isPersonal("09121234567")); XCTAssertTrue(AdText.isPersonal("+15550100"))
        XCTAssertFalse(AdText.isPersonal("+983000123456")); XCTAssertFalse(AdText.isPersonal("02188776655")); XCTAssertFalse(AdText.isPersonal("SamanTel")); XCTAssertFalse(AdText.isPersonal("9000"))
    }
}
