import Testing
@testable import Shopping

@Suite("New app export names", .tags(.unit))
struct NewAppExportNamesTests {
    @Test("Names are trimmed and a blank name is refused")
    func trimsAndRefusesBlank() {
        var names = NewAppExportNames(reserving: ["  Milk \n", "   "])
        #expect(names.unique("  Milk \n") == "Milk")
        #expect(names.unique("   ") == nil)
    }

    @Test("A repeated name, ignoring case and surrounding spaces, is numbered")
    func numbersRepeats() {
        var names = NewAppExportNames(reserving: ["Milk", "milk", " MILK "])
        #expect(names.unique("Milk") == "Milk")
        #expect(names.unique("milk") == "milk (2)")
        #expect(names.unique(" MILK ") == "MILK (3)")
    }

    @Test("A number never takes a name another record already has")
    func skipsNumbersInUse() {
        var names = NewAppExportNames(reserving: ["Milk", "Milk", "milk (2)"])
        #expect(names.unique("Milk") == "Milk")
        #expect(names.unique("Milk") == "Milk (3)")
        #expect(names.unique("milk (2)") == "milk (2)")
    }
}
