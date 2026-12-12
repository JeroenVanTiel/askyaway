// Call links for a linked contact number: phone, FaceTime and WhatsApp. Foundation only.
import Foundation

public struct CallLinks: Equatable, Sendable {
    public let phone: URL
    public let faceTime: URL
    /// Nil when the number has no country code: WhatsApp only opens international numbers.
    public let whatsApp: URL?

    /// Nil when the number has no digits.
    public init?(number: String) {
        let trimmed = number.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.filter(\.isASCIIDigit)
        guard !digits.isEmpty else { return nil }
        let international: String?
        if trimmed.hasPrefix("+") {
            international = digits
        } else if digits.hasPrefix("00") {
            international = String(digits.dropFirst(2))
        } else {
            international = nil
        }
        let dial = international.map { "+" + $0 } ?? digits
        guard let phone = URL(string: "tel:" + dial), let faceTime = URL(string: "facetime:" + dial) else { return nil }
        self.phone = phone
        self.faceTime = faceTime
        self.whatsApp = international.flatMap { $0.isEmpty ? nil : URL(string: "whatsapp://send?phone=" + $0) }
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
