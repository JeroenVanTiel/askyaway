import ContactsUI
import UIKit

/// The system contact picker (no Contacts permission needed). Only the one phone number the user picks
/// is handed back; nothing else from the contact is read or kept. A contact with one number is picked
/// with one tap; with several, the user taps the number.
@MainActor
final class ContactPicker: NSObject, CNContactPickerDelegate {
    /// Keeps the delegate alive while the picker is on screen.
    private static var current: ContactPicker?
    private let onPick: (String) -> Void

    private init(onPick: @escaping (String) -> Void) {
        self.onPick = onPick
    }

    /// Presented from the top view controller: a picker inside a SwiftUI sheet closes itself at once.
    static func present(onPick: @escaping (String) -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let picker = CNContactPickerViewController()
        let delegate = ContactPicker(onPick: onPick)
        current = delegate
        picker.delegate = delegate
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        picker.predicateForSelectionOfProperty = NSPredicate(format: "key == 'phoneNumbers'")
        top.present(picker, animated: true)
    }

    nonisolated func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
        let number = contact.phoneNumbers.first?.value.stringValue
        MainActor.assumeIsolated { finish(number) }
    }

    nonisolated func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
        let number = (contactProperty.value as? CNPhoneNumber)?.stringValue
        MainActor.assumeIsolated { finish(number) }
    }

    nonisolated func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        MainActor.assumeIsolated { Self.current = nil }
    }

    private func finish(_ number: String?) {
        if let number, !number.trimmingCharacters(in: .whitespaces).isEmpty { onPick(number) }
        Self.current = nil
    }
}
