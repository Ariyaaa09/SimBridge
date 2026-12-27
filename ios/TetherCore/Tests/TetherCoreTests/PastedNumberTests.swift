import XCTest
@testable import TetherCore

/// Paste on the Keypad (PhoneNumber.dialable).
final class PastedNumberTests: XCTestCase {
    private let cases: [(String, String)] = [
        ("09121234567", "09121234567"), ("+98 912 123 4567", "+989121234567"), ("(021) 1234-5678", "02112345678"),
        ("۰۹۱۲ ۱۲۳ ۴۵۶۷", "09121234567"), ("\u{200E}+98 912 123 4567\u{200F}\n", "+989121234567"), ("tel:+982112345678", "+982112345678"),
        ("*140#", "*140#"), ("*۱۴۰*۱۱#", "*140*11#"), ("برای خرید بسته کد *140*11# را شماره‌گیری کنید", "*140*11#"),
        ("شماره من ۰۹۱۲۱۲۳۴۵۶۷ است", "09121234567"), ("Call 0912 123 4567 before 5", "09121234567"),
        ("09121234567\n09351234567", "09121234567"), ("110", "110"),
        ("سلام خوبی؟", ""), ("", ""), ("+ - ()", ""), ("Meeting on 2024-11-23 at the office", ""),
    ]

    func testWhatIsTakenOutOfACopiedText() {
        for (copied, number) in cases { XCTAssertEqual(PhoneNumber.dialable(copied), number, copied) }
    }
}
