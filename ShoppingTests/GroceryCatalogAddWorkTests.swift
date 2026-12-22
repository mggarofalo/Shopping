import CoreData
import SwiftUI
import UIKit
import XCTest
@testable import Shopping

/// Add to Groceries rebuilt its need index for every catalog item while `Urgent only` was on,
/// and computed its sections twice per body, so each keystroke scanned every need once per
/// item (SHOPPING-543). It must build the index once per body and list the same items.
@MainActor
final class GroceryCatalogAddWorkTests: XCTestCase {
    func testTypingBuildsTheNeedIndexOncePerBody() async throws {
        for urgentOnly in [false, true] {
            let fixture = try ShoppingPreviewFixtures.make(.performance)
            var screen: UIWindow? = try host(fixture, urgentOnly: urgentOnly)
            var failure: Error?
            do {
                try await assertTypingBuildsOneIndexPerBody(in: try XCTUnwrap(screen), urgentOnly: urgentOnly)
            } catch {
                failure = error
            }
            try await release(&screen)
            if let failure { throw failure }
        }
    }

    func testTheSheetListsTheSameItemsAsAPerItemIndex() throws {
        let fixture = try ShoppingPreviewFixtures.make(.performance)
        let context = fixture.persistence.container.viewContext
        let canonicalList = GroceryRowScope.canonicalList(try context.fetch(GroceryList.fetchRequest()),
            households: try context.fetch(Household.fetchRequest()), selection: fixture.selection)
        XCTAssertNotNil(canonicalList)
        let needs = try context.fetch(Need.fetchRequest())
        let scopedItems = GroceryRowScope.validItems(try context.fetch(Item.fetchRequest()), canonicalList: canonicalList)
            .sorted { $0.name < $1.name }
        let stores = GroceryRowScope.validStores(try context.fetch(Store.fetchRequest()), canonicalList: canonicalList)
        let activeStoreIDs = Set(stores.filter { !$0.isArchived }.map(\.id))
        let category = try XCTUnwrap(scopedItems.first?.category?.id)
        var listedAny = Set<Bool>()
        for urgentOnly in [false, true] {
            for storeID in [nil, stores.first?.id] {
                for categoryID in [nil, category] {
                    for search in ["", "item 01", "Catalog item 0003", "catalgo item 0042", "nothing like it"] {
                        let scope = GroceryAddScope(householdID: fixture.ids.householdID, listID: fixture.ids.listID,
                            selectedStoreID: storeID, selectedStoreName: nil, categoryID: categoryID,
                            urgentOnly: urgentOnly)
                        let purchaseFilter = PurchaseFilter(selectedStoreID: storeID,
                            includedStoreIDs: [], excludedStoreIDs: [])
                        let listed = GroceryCatalogAddView.catalogItems(scopedItems,
                            activeNeeds: ActiveRememberedNeedIndex(needs: needs, canonicalList: canonicalList,
                                                                   outstandingNeedIDs: nil),
                            activeStoreIDs: activeStoreIDs, purchaseFilter: purchaseFilter,
                            scope: scope, search: search).map(\.id)
                        let expected = Self.itemsListedBefore543(scopedItems, needs: needs,
                            canonicalList: canonicalList, activeStoreIDs: activeStoreIDs,
                            purchaseFilter: purchaseFilter, scope: scope, search: search).map(\.id)
                        XCTAssertEqual(listed, expected,
                            "urgentOnly=\(urgentOnly) store=\(storeID != nil) category=\(categoryID != nil) search=\(search)")
                        listedAny.insert(!expected.isEmpty)
                    }
                }
            }
        }
        XCTAssertEqual(listedAny, [true, false], "The cases must include listed and empty results")
    }

    /// The sheet's item list as it was before SHOPPING-543, frozen: the index is rebuilt for each item.
    private static func itemsListedBefore543(
        _ scopedItems: [Item], needs: [Need], canonicalList: GroceryList?, activeStoreIDs: Set<UUID>,
        purchaseFilter: PurchaseFilter, scope: GroceryAddScope, search: String
    ) -> [Item] {
        let eligible = scopedItems.filter { item in
            guard !item.isArchived,
                  scope.categoryID == nil || item.category?.id == scope.categoryID,
                  !scope.urgentOnly || ActiveRememberedNeedIndex(needs: needs, canonicalList: canonicalList,
                      outstandingNeedIDs: nil)[item.id]?.urgency == NeedUrgency.urgent.rawValue
            else { return false }
            return purchaseFilter.matches(item.purchaseRule, activeStoreIDs: activeStoreIDs)
        }
        let shown = Set(GroceryCatalogAddView.resultIDs(for: search,
            among: eligible.map { CatalogSuggestionCandidate(id: $0.id, name: $0.name) }))
        return eligible.filter { shown.contains($0.id) }
    }

    private func assertTypingBuildsOneIndexPerBody(in window: UIWindow, urgentOnly: Bool) async throws {
        var field: UISearchTextField?
        try await waitForState("search field shown", timeout: .seconds(10)) {
            field = window.firstDescendant(UISearchTextField.self) { _ in true }
            return field != nil && GroceryCatalogAddView.bodyEvaluationCount > 0
        }
        let search = try XCTUnwrap(field)
        // Both counters change only inside a body, on this actor, so they are read between bodies.
        GroceryCatalogAddView.needIndexBuildCount = 0
        GroceryCatalogAddView.bodyEvaluationCount = 0
        let typed = "item 01"
        for character in typed {
            let bodies = GroceryCatalogAddView.bodyEvaluationCount
            search.insertText(String(character))
            // The keystroke has reached the sheet once its search binding has evaluated a body.
            try await waitForState("body after typing \(character)", timeout: .seconds(10)) {
                GroceryCatalogAddView.bodyEvaluationCount > bodies
            }
        }
        let builds = GroceryCatalogAddView.needIndexBuildCount
        let bodies = GroceryCatalogAddView.bodyEvaluationCount
        print(String(format: "SHOPPING-543 typing: urgentOnly=%@ keystrokes=%d bodies=%d indexBuilds=%d perKeystroke=%.1f",
            urgentOnly ? "yes" : "no", typed.count, bodies, builds, Double(builds) / Double(typed.count)))
        XCTAssertGreaterThan(bodies, 0, "Typing did not reach the sheet")
        XCTAssertEqual(builds, bodies, "urgentOnly=\(urgentOnly): the need index was built more than once per body")
    }

    private func host(_ fixture: ShoppingPreviewEnvironment, urgentOnly: Bool) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        let scope = GroceryAddScope(householdID: fixture.ids.householdID, listID: fixture.ids.listID,
            selectedStoreID: nil, selectedStoreName: nil, urgentOnly: urgentOnly)
        window.rootViewController = UIHostingController(rootView:
            GroceryCatalogAddView(scope: scope, onCompleted: { _ in }, onOneTime: { _, _ in })
                .environment(\.managedObjectContext, fixture.persistence.container.viewContext)
                .environment(\.needService, fixture.service)
                .environment(\.persistenceSelection, fixture.selection))
        window.makeKeyAndVisible()
        return window
    }

    private func release(_ window: inout UIWindow?) async throws {
        weak var hostingController: UIViewController?
        if let shown = window {
            hostingController = shown.rootViewController
            shown.isHidden = true
            shown.rootViewController = nil
        }
        window = nil
        try await waitForState("screen released") { hostingController == nil }
    }
}

private extension UIView {
    func firstDescendant<View: UIView>(_ type: View.Type, where matches: (View) -> Bool) -> View? {
        if let view = self as? View, matches(view) { return view }
        for subview in subviews {
            if let match = subview.firstDescendant(type, where: matches) { return match }
        }
        return nil
    }
}
