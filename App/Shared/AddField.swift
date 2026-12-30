import SwiftUI
import UIKit

/// A text field that adds one thing per Return: the list's add bar and Settings' add rows.
/// It is UIKit's because SwiftUI's `TextField` gives up focus on
/// Return: setting focus again in `onSubmit` drops the keyboard and raises it a second time
/// (seen on iOS 27.2), and the spec allows it to rise once. Here Return keeps the keyboard
/// unless `submit` says to let it go. Replace this with `TextField` when SwiftUI can keep
/// focus through a submit.
struct AddField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var borderStyle = UITextField.BorderStyle.roundedRect
    /// The least height the field takes, so all of a taller container is the field to a finger.
    var minHeight: CGFloat = 0
    /// A number that goes up each time the field is to take the keyboard without a tap, and
    /// the last one a field took. Together they let a request made before the field exists
    /// be taken once, by the field that then appears.
    var focus = 0
    var focusTaken = Binding.constant(0)
    /// Called on Return. Returns whether the field keeps the keyboard.
    let submit: () -> Bool

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.minHeight = minHeight
        field.placeholder = placeholder
        field.borderStyle = borderStyle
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

    func updateUIView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
        if focus != focusTaken.wrappedValue {
            focusTaken.wrappedValue = focus
            field.takeKeyboard()
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    /// Marks the moment the field is asked to take the keyboard, which a tap does at once.
    /// (`textFieldShouldBeginEditing` is no use for this: UIKit also calls it with no tap.)
    final class Field: UITextField {
        var minHeight: CGFloat = 0
        private var takesKeyboardInWindow = false

        /// Takes the keyboard now, or the moment the field is in a window: at a cold start
        /// and after a change of tab the request comes first.
        func takeKeyboard() {
            if window == nil {
                takesKeyboardInWindow = true
            } else {
                _ = becomeFirstResponder()
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, takesKeyboardInWindow else { return }
            takesKeyboardInWindow = false
            _ = becomeFirstResponder()
        }

        override var intrinsicContentSize: CGSize {
            let size = super.intrinsicContentSize
            return CGSize(width: size.width, height: max(size.height, minHeight))
        }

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
            // Now, not at SwiftUI's next update: a key that arrives first would be appended to
            // the name just added, and the two would be added as one.
            field.text = parent.text
            return false
        }
    }
}
