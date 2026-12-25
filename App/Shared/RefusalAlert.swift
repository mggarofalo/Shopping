import ShoppingCore
import SwiftUI

extension View {
    /// The one way to tell the shopper a command was refused. Keep a `@State var refusal: Refusal?`,
    /// set it in the `catch` of `state.run`, and attach this once to the screen or sheet.
    func refusalAlert(_ refusal: Binding<Refusal?>) -> some View {
        alert(refusal.wrappedValue?.message ?? "", isPresented: refusal.isPresent()) {
            Button("OK") {}
        }
    }
}

extension Binding {
    /// True while the optional holds a value; setting it to false clears the value.
    func isPresent<Wrapped>() -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}
