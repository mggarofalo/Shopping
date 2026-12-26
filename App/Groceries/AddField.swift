import SwiftUI
import UIKit

/// The add bar's text field. It is UIKit's because SwiftUI's `TextField` gives up focus on
/// Return: setting focus again in `onSubmit` drops the keyboard and raises it a second time
/// (seen on iOS 27.2), and the spec allows it to rise once. Here Return keeps the keyboard
/// unless `submit` says to let it go. Replace this with `TextField` when SwiftUI can keep
/// focus through a submit.
struct AddField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isEditing: Bool
    /// Called on Return. Returns whether the field keeps the keyboard.
    let submit: () -> Bool

    func makeUIView(context: Context) -> UITextField {
        let field = Field()
        field.placeholder = "Add an item"
        field.borderStyle = .roundedRect
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.autocapitalizationType = .sentences
        // Return would accept a pending correction and change a brand or produce name as it is added.
        field.autocorrectionType = .no
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        field.setContentHuggingPriority(.defaultHigh, for: .vertical)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    /// Marks the moment the field is asked to take the keyboard, which a tap does at once.
    /// (`textFieldShouldBeginEditing` is no use for this: UIKit also calls it with no tap.)
    private final class Field: UITextField {
        override func becomeFirstResponder() -> Bool {
            if !isFirstResponder { Signpost.keyboard.begin() }
            return super.becomeFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AddField

        init(_ parent: AddField) {
            self.parent = parent
            super.init()
            NotificationCenter.default.addObserver(
                self, selector: #selector(keyboardWillShow), name: UIResponder.keyboardWillShowNotification, object: nil
            )
        }

        @objc func keyboardWillShow() {
            Signpost.keyboard.end()
        }

        @objc func changed(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            if !parent.submit() { field.resignFirstResponder() }
            return false
        }

        func textFieldDidBeginEditing(_ field: UITextField) {
            parent.isEditing = true
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            parent.isEditing = false
        }
    }
}
