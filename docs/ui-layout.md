# Shared list and selection UI

Catalog is the reference for item rows. Stores is the reference for selection and creation controls. Read this with the [responsiveness contract](ui-responsiveness.md) before changing these screens.

## Item rows

- Catalog and Grocery rows share `ShoppingItemRowContent`: the name, notes and other supporting lines lead, and store names trail in the narrower column of `ShoppingItemColumns` (2:1). Groceries keep inline person assignment, and a selected-store purchase-rule symbol precedes the trailing store names. At accessibility sizes the name gets the full width and the right-aligned store summary follows it, so names wrap between words instead of hyphenating in a narrow column. Adding or clearing quantity must not move the store summary to a different column.
- Keep the grocery edit button at least 44 points tall, including the space beside short titles. The trailing store summary is inside that button. `ShoppingItemColumns` aligns the first text baselines so the smaller store label stays aligned when that hit area grows, and exposes that baseline so the grocery quantity aligns with the name's first line.
- `ShoppingItemRowContent` pads its text by `itemTextVerticalPadding` (8 points) inside the caller's 44-point minimum. Single-line rows keep the 56-point standard height; rows with notes or wrapped text grow, and their text stays at least 14 points from the cell edge, clear of the rounded section corners. Never put this padding outside a nested 44-point frame, or every single-line row grows.
- Use `ShoppingItemStoreSummary` for store-name fitting and omitted-store counts. The row must still announce the complete store summary, including archived restrictions and unresolved identities. Keep selected-store purchase-rule symbols accessible through the row value.
- Apply `shoppingItemRow()` to the entire row: measure the content, enforce the 44-point minimum, then apply four points of vertical padding on each side. Apply `shoppingListRowInsets()` once. Applying padding before the minimum produces a shorter row and was the source of Grocery/Catalog drift.
- Use the same `shoppingItemRow()` padding order for personal-cart and Stores/Categories/People management rows, including native selection mode. Do not apply the padding again inside a nested button label.
- `ShoppingStatusRowLabel` keeps a short status, such as Archived in management rows or On grocery list in Add to Groceries and editor suggestions, right-aligned beside the name at standard sizes and below the full-width name at accessibility sizes. Never give a row status its own line at standard sizes.
- Grocery, In cart, My cart and Catalog lists use `shoppingItemList()` for their inset-grouped style and 8-point section spacing. Keep the home and scope controls in one section above the item sections on both pages. Catalog's default section spacing and separate home-control section once added about 10 points above each category header.
- Native lists and forms inherit a 56-point row minimum from the iPhone app root. Settings uses native insets throughout; do not mix thin item insets into native navigation or picker rows. Controls, supporting copy and multiline fields retain their intrinsic height.
- Catalog names wrap vertically, just like grocery names; never force one line to normalize row heights.
- Quantities use quiet, unboxed `6×` typography in a native button beside the main grocery content. Keep its 44-point hit region inside the label, and wrap the button in `ShoppingRowAccessoryLayout`: the row measures the quantity by its text and the hit region reaches into the row padding, so a quantity never makes a row taller than the same Catalog row. A baseline-aligned 44-point frame made Grocery quantity rows one point taller. At accessibility sizes the full-width name and its right-aligned store names come first, followed by notes and quantity side by side; long notes must not push quantity to the end of the row. The name announces the complete summary once.
- Quantity entry uses a compact native form that grows with text size with a full wrapping item name, numeric keyboard, inline clear button, Cancel and Done. At accessibility sizes, show full context before opening the keyboard. The item editor places labeled Quantity immediately after the name, with an Optional placeholder. Show range guidance only for invalid input. Accept blank or whole ASCII digits from 1 through 99; invalid text must not silently clear a quantity. Preserve other retained draft fields using the last valid quantity.
- Capture quantity and revision together when presenting the quick editor. Unchanged Done performs no mutation; an observed item change blocks submission until the editor is reopened. Existing parent command/pending guards still apply.
- My cart's Remove swipe action uses `role: .destructive`, so a full swipe collapses the row like a native deletion. The presentation removes the row in the same update and restores it, with a toast, only if the local commit fails. Never delay a removal to wait for a commit.
- Minimum height is not fixed height. Notes, quantity controls and accessibility-sized text may expand a row. Keep the quantity entry button at least 44 points in each direction and allow their layout to adapt at accessibility sizes. Never clip supporting text to force equal heights for different content.

## Stale list notice

When a list has loaded once and a later read fails or comes back partial, keep the last complete rows and show one notice section directly below the scope controls and above the first category section. It states that the list shown is the last one that loaded, gives the read's message in secondary footnote text, and offers a borderless Try Again. Never replace loaded rows with the full-screen failure state; that state is only for a list that has never loaded (`shopping.groceries.loadFailed`). Groceries' notice is `shopping.groceries.staleNotice`.

## Store and filter controls

Use `ShoppingScopeLabel` for Store and Filters, including menus. Resolve the unselected Store placeholder at the caller; never replace a matching saved store name. It owns the font, symbol scale, multiline fitting and minimum label height. Keep the store picker left and Filters right in the scrolling list header; stack them at accessibility sizes. Keep the X to clear store scope. Do not add a redundant All control.

## Search

Every searched list uses `shoppingSearchable(text:isPresented:prompt:)`: Groceries, In cart, My cart, Catalog and Add to Groceries. It owns the one search presentation, a field pinned in the navigation drawer below the title. Do not call `.searchable` directly, choose another placement, or add a custom search field to a list. The automatic drawer collapses when a list scrolls, when a scrolled tab reappears and on a pushed list, which hid the Catalog field after a tab switch and the In cart field entirely (SHOPPING-268). A list that filters by search text must show that field: the In cart and My cart lists pushed from Groceries show the Groceries search they share, and a saved cart keeps its own. A text field that picks a record inside a form, such as the promotion catalog search, is not a list search.

`SearchPresentationUITests` switches tabs on long lists, scrolls, pushes In cart and My cart and opens Add to Groceries, then checks that each field is hittable in the top drawer. Review its screenshot attachments for the shared style.

## Home selection

Settings owns the home picker, placed at the start of its native scrolling list.
Keep the current home name, local-device distinction, and accessible selection
value on that control. Groceries, Catalog and carts show only read-only home
context when multiple homes or a retained local home make it useful. Keep the
onboarding, unavailable-home and invitation routes in `PersistenceRootView` so
home selection remains reachable before the tab interface is available.

## Select and Add controls

Use `ShoppingCollectionToolbar` for Catalog, Stores, Categories and People. It owns the native toolbar placements and shared normal/selection states:

- Normal: Select text and the plus control together.
- Selection: Done clears the selected IDs and returns to normal mode; Select All toggles all visible records and becomes Deselect All.
- Use native `List(selection:)`, stable identity tags and `EditMode` for multiselection and reordering. Keep selected-row actions separate from rename-on-tap.

Use `ShoppingAddButton` for navigation creation controls, including the grocery plus. It owns the symbol font and scale, icon-only presentation and full accessible action label. Do not substitute an `EditButton` or a checkmark-only Select control on individual Settings screens.

Selected commands capture IDs/revisions and run through the background management worker. Deletion previews must retain referenced records, skip newer changes and preserve the promised disposition. A changed assignment must not escalate a preview from archive to permanent deletion.

## Primary bottom action

A screen's single primary action at the bottom, such as My cart's Check out, is a `ToolbarItem(placement: .bottomBar)` button with `.borderedProminent` style. Do not build a custom bar in a `safeAreaInset` for it. A pushed screen with a primary bottom action hides the tab bar with `.toolbar(.hidden, for: .tabBar)`, as UIKit's `hidesBottomBarWhenPushed` does; iOS 26 floats the tab bar over a bottom toolbar, which hid Check out under it. The title states the action and its count, as in `Check out (3)`, and the button carries a stable accessibility identifier (`shopping.personalCart.checkout`). Hide the item when there is nothing to act on; disable it only while it is temporarily unavailable. Batch-selection bars in a `safeAreaInset` (Catalog, Stores, Categories, People) are multi-action edit-mode bars, not primary actions, and are unchanged by this rule. The legacy In cart screen (`CartedGroceriesView`, used before personal carts) predates this rule: its checkout is still a circular icon-only button in a bottom `safeAreaInset` (`shopping.checkout.start`). Do not copy it into new screens.

## Toasts

`ShoppingToastCenter` owns transient feedback, and `ShoppingToastHost` renders it as floating cards at the bottom.

- A toast must never cover a bottom toolbar or a bottom safe-area bar. A screen with either applies `shoppingToastHost()` to its content, inside any bottom `safeAreaInset`, so the screen's safe area lifts its toasts above the bar. While a screen host is visible, the app-wide host in `ContentView` yields to it. Other screens use the app-wide host above the tab bar.
- Only the card takes touches. Tapping the card or swiping it down or sideways dismisses it, and VoiceOver offers a Dismiss action on the message. The card's own action button, such as Undo or Show all, still performs that action. A dismissed card fades where it is. Sliding it down carried its tap target over the tab bar and swallowed the next tab tap.
- Consecutive actionless toasts of the same kind coalesce: pass a `ShoppingToastCoalescing` key and a counted summary, as cart adds do ("3 items moved to In cart."). The newest toast is replaced and its dismissal window restarts. Toasts with actions never coalesce, because each Undo belongs to one change.
- The host announces each message, including a coalesced update, so callers do not post a second announcement.

`PersonalCartUITests/testCheckoutStaysHittableBesideDismissibleCoalescedCartToasts` holds toasts with `SHOPPING_UI_TEST_HOLD_TOASTS`, so the timer cannot satisfy the proof. It checks that Checkout is hittable and below a visible toast, that a swipe dismisses the toast, that cart adds coalesce into one toast, and that Checkout is hidden in an empty cart. `ShoppingAppearanceUITests/testCompactGroceryAndPersonalCartTablesAtStandardAndLargeText` repeats the placement check in light mode at Large and in dark mode at AX XXXL.

## Accent and semantic colors

Use `Color.groceryAccent` or the inherited tint for affirmative actions and selected
states. The adaptive `AccentColor` asset is also configured as the iPhone app's
global accent, so native controls and `Color.accentColor` use the same palette.
Apply tint above the persistence root so onboarding, home sheets and recovery
share the tab UI's accent. Preserve urgent-item styling (`groceryUrgent`), orange
warning/removal-from-cart/archive actions and red destructive actions.

Where the accent fills behind white symbols or text (swipe actions and
`.borderedProminent` buttons), use `Color.groceryAccentFill` instead. It matches the
accent except in dark appearance with Increase Contrast, where the accent lightens for
contrast against the background and the fill darkens for contrast against white.
`AppPresentationTests/testCustomColoursStrengthenWithIncreaseContrast` checks both.

`AppPresentationTests/testGroceryAccentSharesTheGlobalAdaptivePalette` checks the
global asset and explicit accent resolve to the same light and dark colors.
Appearance screenshot review must still verify native controls, selections,
quantity buttons and swipe actions; the palette test alone cannot prove rendered
color consistency or contrast.

## Verification

`ShoppingAppearanceUITests/testGroceryAndCatalogShareRowHeightAndFilterControlDimensions` checks equal bare-row heights, scope-control dimensions and plus dimensions. `testGroceryStoreNamesTrailLikeCatalogAndRowsSizeToContent` checks trailing grocery store names in the Catalog column, notes under the name, content-sized rows and corner clearance at Large, and stores stacked below the full-width name at AX XXXL. `testEquivalentGroceryAndCatalogRowsAndSectionsMatch` compares equivalent rows (single line, two-line store summary, quantity, and notes at Large) and section spacing on both pages within 0.5 points at Large and AX XXXL. `testCatalogColumnsPreserveLongTextAndCompleteStoreAccessibility` keeps the 2:1 width bound at Large and the full-width name at AX XXXL. The existing column and content-sized table tests retain long notes, large text, assignment and quantity/cart proof. `CategoryManagementUITests` checks native selection across management screens, People selection/reset and safe removal. Review their screenshot attachments as well as geometry assertions. `StoreManagementTests` owns the person-batch safety rules.
