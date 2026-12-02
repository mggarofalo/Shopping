import Testing
@testable import Shopping

@Suite("Grocery editor mode", .tags(.unit, .critical))
struct GroceryEditorModeTests {
    private static let mutations: [GroceryEditorMode.Mutation] = [.saving, .removing, .applyingSuggestion]

    @Test("Every in-flight write disables edits and dismissal and refuses a second write")
    func inFlightWritesLockTheEditor() {
        for running in Self.mutations {
            for promotion in [nil, GroceryPromotionChoice.create, .existing] {
                var mode = GroceryEditorMode.editing(promotion: promotion)
                let started1 = mode.begin(running)
                #expect(started1)
                #expect(!mode.acceptsEdits)
                #expect(mode.isInFlight)
                #expect(mode.mutation == running)
                #expect(mode.promotion == promotion, "The form keeps its shape while the write runs")
                for next in Self.mutations {
                    let started2 = mode.begin(next)
                    #expect(!started2)
                    #expect(mode.mutation == running)
                }
                mode.enterPromotion(eligible: true)
                mode.exitPromotion()
                mode.choosePromotion(.existing)
                #expect(mode == .inFlight(running, promotion: promotion))
            }
        }
    }

    @Test("A failed write returns to editing with the same promotion")
    func failedWriteResumesEditing() {
        var mode = GroceryEditorMode.editing(promotion: .existing)
        let started3 = mode.begin(.saving)
        #expect(started3)
        mode.finish()
        #expect(mode == .editing(promotion: .existing))
        #expect(mode.acceptsEdits)
        #expect(!mode.isInFlight)
    }

    @Test("After a committed create, a scope change cannot lead to a second create")
    func committedCreateRefusesAnotherSave() {
        var mode = GroceryEditorMode.initial
        let started4 = mode.begin(.saving)
        #expect(started4)
        mode.commit()
        // The editor's write task always calls finish() on exit, including when it returns
        // early because the household or list changed after the write committed.
        mode.finish()
        #expect(mode == .committed(promotion: nil))
        #expect(!mode.acceptsEdits, "Save and the form stay disabled")
        #expect(!mode.isInFlight, "The editor can still be closed")
        for next in Self.mutations {
            let started5 = mode.begin(next)
            #expect(!started5, "No second write after \(next)")
        }
        mode.enterPromotion(eligible: true)
        #expect(mode == .committed(promotion: nil))
    }

    @Test("Commit and finish do nothing unless a write is running")
    func transitionsRequireAWrite() {
        var mode = GroceryEditorMode.editing(promotion: .create)
        mode.commit()
        #expect(mode == .editing(promotion: .create))
        mode.finish()
        #expect(mode == .editing(promotion: .create))
    }

    @Test("Promotion is entered only when eligible and changed only while promoting")
    func promotionTransitions() {
        var mode = GroceryEditorMode.initial
        mode.enterPromotion(eligible: false)
        #expect(!mode.isPromoting)
        mode.choosePromotion(.existing)
        #expect(!mode.isPromoting, "Choosing a promotion does not start one")

        mode.enterPromotion(eligible: true)
        #expect(mode.promotion == .create)
        mode.choosePromotion(.existing)
        #expect(mode.promotion == .existing)
        mode.exitPromotion()
        #expect(mode == .initial)
    }

    @Test("A restored draft keeps its promotion only when promotion is still eligible")
    func restoredPromotionIsValidated() {
        var eligible = GroceryEditorMode.initial
        eligible.restorePromotion(isPromoting: true, choice: "existing", eligible: true)
        #expect(eligible.promotion == .existing)

        var unknownChoice = GroceryEditorMode.initial
        unknownChoice.restorePromotion(isPromoting: true, choice: "unknown", eligible: true)
        #expect(unknownChoice.promotion == .create)

        var ineligible = GroceryEditorMode.initial
        ineligible.restorePromotion(isPromoting: true, choice: "existing", eligible: false)
        #expect(ineligible == .initial, "A need that is no longer one-time is not promoted")

        var notPromoting = GroceryEditorMode.initial
        notPromoting.restorePromotion(isPromoting: false, choice: "existing", eligible: true)
        #expect(notPromoting == .initial)
    }

    @Test("Draft promotion choices keep their stored raw values")
    func storedChoiceValues() {
        #expect(GroceryPromotionChoice.create.rawValue == "create")
        #expect(GroceryPromotionChoice.existing.rawValue == "existing")
    }
}
