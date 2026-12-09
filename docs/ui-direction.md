# Native grocery UI direction

Audience: a couple planning and shopping across familiar stores. Primary task: see what must be bought here, what may be bought here, and mark the same household grocery as carted.

## Compact visual tokens
- Canvas: adaptive system background (light #FFFFFF); supporting surfaces: system grouped background (light #F2F2F7).
- Text: native adaptive primary label. Grocery and catalog supporting text use a stronger adaptive gray (#595959 light, #BFBFBF dark) for small-caption contrast.
- Primary action/selected store: adaptive grocery green (#1A523B light, #59B88C dark).
- Urgency: adaptive orange (#993312 light, #F2944D dark), shown with an urgency icon and an accessible urgency value; never color alone.
- Type: native SF text styles for Dynamic Type—largeTitle, headline, body, subheadline, caption. SF is deliberate for one-handed native iPhone use, rather than importing a web display face.
- Appearance: a device-local System, Light or Dark preference applies at the app root, including sheets and recovery. System is the default.
- Controls: native 44pt minimum tap regions; list rows grow for long names and accessibility type sizes. No fixed-height text clipping.

## Layout choices
The [shared UI reference](ui-layout.md) owns rows, scope controls, search and toolbars, and the OpenSpec specs (`grocery-list`, `grocery-list-filters`, `grocery-item-editor`, `legacy-cart`, `personal-cart`) own behaviour and copy. This sketch shows the current Groceries layout with Costco selected:

    Recently cleared   Groceries     In cart (2)   +
    Search groceries
    Costco v  ×                            Filters

    PRODUCE
    Frozen strawberries (!)      [closed padlock] Costco   2×
    Bananas                         [open padlock] Any Store

    DAIRY
    Milk (Alex)                     [open padlock] Any Store

    Groceries       Catalog       Settings

Left-align names and supporting detail; store names trail in the narrower column, and a set quantity shows as `N×`. Tapping a row edits it. The trailing swipe moves the grocery to the cart (also the full swipe) or removes it with Undo. Checkout and cart clearing happen from the cart screens; no Delete all control exists.

Groceries, In cart and Catalog group rows by category in Settings order; purchase rules never create groups. A selected store narrows Groceries to eligible rows and marks each with an `Only buy here` (closed padlock) or `Can buy here` (open padlock) symbol. Search is shared by Groceries, In cart and My cart; the legacy In cart screen also shares the store and filters, while My cart lists the whole cart. Catalog has independent search and filters, is always grouped by category, and has no grocery store scope control. No urgency headings or purchase-rule captions are needed.

Empty household: Add groceries is the primary action. Empty filtered result: explain no matches and Reset filters; don't imply the underlying list is empty. Catalog has reusable items only; Recently cleared is explicit recovery, never a suggestion source. Forms stage data until Save and preserve input on failure.

## Review against brief
This is a native utility, so avoid a marketing hero, decorative cards, gradients, custom animation or artificial branding. Row symbols carry the buying distinction; saved rules remain editable in details. No retailer-stock claims, trips, events, reminders or price engine. Native text scaling, VoiceOver labels, reduced motion and clear item state have priority over ornamental novelty.

Implementation follows Plane issue dependencies. Navigation destinations may be scaffolded first; usable add/edit and safe clear are completed by their dedicated issues before any MVP claim.

## Store management and purchase rules

Settings supports explicit store creation, staged rename, exact-set ordering, and archive/restore. Archive preserves catalog relationships and groceries. Archived store restrictions remain known; they do not make a grocery eligible at a current store. All and Catalog retain these items without a Needs store label; details expose saved purchase rules for editing.

No store restriction defaults to Any store, including existing records. Selecting the first store restricts the item; removing the last returns it to Any store. The picker also supports explicit Any store alongside selected stores. Existing archived store choices may remain alongside an active store or Any store; unavailable identities can be explicitly removed. Choices and inline existing-store suggestions use the selected list's household object and persistent store, and exclude ambiguous store IDs.

Add store opens within the purchase-rule form. Cancel leaves the grocery draft intact. Save store explicitly adds household metadata and selects that store; the grocery remains staged until Add. Canceling the parent after Save store retains that explicitly saved store but creates no grocery or catalog entry.

## Reusable catalog

Catalog stores general item knowledge independently of current demand. Create/edit stages the name, reusable item notes, optional category, Any store choice, and explicit stores; category selection appears before Where to buy. Save submits them in one atomic command. The full catalog row opens its editor. Cancel makes no catalog or grocery change. A new item starts with the current catalog availability-store filter as its explicit store, or defaults to Any store when viewing all stores. Existing items always start with their own saved rules.

Catalog, Stores, and Categories keep Select visible beside Add. Touch and hold opens the system context menu, where Select enters selection with that row selected alongside its row actions. Selection uses the system list behavior, including the native two-finger pan to extend selection and scroll. The title reports the selected count, Select All remains visible, and the bottom action bar exposes the same actions available from a row swipe. Edit is available for exactly one selected store or category; destructive actions are red.

Search shows existing matches before creation. Introducing a normalized same-name item through creation or rename requires an explicit distinct-item choice; editing an already intentional same-name variant does not require reconfirming its identity. Match selection opens that existing item's staged editor and does not add a grocery.

Available at store first limits eligibility. Include stores (any selected), Exclude stores (none selected), text, and optional category then narrow the result. Filter chips expose explicit store membership and can be removed individually. Reset filters changes no stored data. Archived items have their own filter, and archive/restore never changes current grocery demand. Discarding a dirty draft during archive or restore requires confirmation.

## Grocery filters and compact rows

All and the selected-store clear icon change only the store selection. Reset filters clears the store, search, urgency, category and explicit store filters; neither action changes groceries. Removable chips make each additional filter visible. Include and exclude selections remain independent, so selecting the same store in both produces no matches until one is removed. Any store never implies explicit store membership.

Grocery and Catalog sections follow the household's category order, with or without a selected store. Within a grocery category, Urgent comes first, then name. Categories remain editable and filterable. Category management supports staged rename, exact reorder and confirmed removal. Removing a category keeps its groceries and catalog items, with their category becoming Uncategorized; it is not grocery deletion.

Rows show the name, assigned person, urgent status with an accessible icon, the trailing store summary, One-time in words, purchase notes and a set quantity (`grocery-list` Row content). They show no `Only buy here` or `Can buy here` caption and no Needs store label. Missing, archived-only or ambiguous store choices remain recoverable in All without widening their eligibility. Valid catalog items and one-time groceries without a store restriction are available at any store.

## Add, edit and recover a grocery

The `grocery-item-editor` and `grocery-needs` specs own the editor. A new item starts as Remember this item with Urgent off. Quantity follows the name as an optional field (blank or 1–99) with an `Optional` placeholder. Remembered items distinguish reusable Item notes from Temporary notes; one-time items have one Notes field. Matching catalog names appear as suggestions: choosing one adds it or opens its existing grocery without changing it. New drafts in a store view start with that store; opening a saved grocery always uses that grocery's own rules, including no explicit stores for Any store.

New remembered Save commits catalog knowledge and current demand together. One-time Save writes only the current grocery. Promotion of an existing one-time grocery remains a separate explicit action. Name collision discovery uses normalized names, and a distinct-item choice applies only to that save attempt.

Remove, from the swipe or the editor, takes effect without confirmation and offers Undo for 10 seconds. Undo restores the grocery only if it was not changed or replaced since, and Recently cleared keeps the removal recoverable after relaunch. Recovery does not create reusable knowledge for one-time groceries. A saved grocery hidden by the current filters receives a Show all action after the local view observes the saved change.

## Checklist and recovery

Moving to the cart and quick quantity changes save immediately. The cart move is a swipe action; a set quantity is a 44-point `N×` button that opens the Quantity sheet. At accessibility text sizes, scope controls scroll with groceries so the header cannot consume the shopping area.

Before personal carts, the In cart screen uses the store, filters and search shown in Groceries and groups by category; changes made there remain on return to Groceries. With personal carts, In cart opens My cart, which lists every entry in the shopper's cart. Rows in a cart offer Remove from cart and Remove.

Clear items in cart previews the exact names, quantities, count and readable scope. Confirmation and retry keep the same captured occurrence IDs and revisions; changed rows are skipped. Cancel does not write. Clear errors remain visible inside the confirmation sheet, and Undo and Recently cleared explain when newer changes prevent restoration. One-time recovery creates no remembered catalog item.

## Explicitly remembering a one-time grocery

An existing one-time grocery stays independent until the user chooses Remember this item and confirms. Create new stages the name, category, purchase rules and separate catalog notes. Use existing shows saved catalog details for an explicitly selected item; those details are read-only. Quantity, purchase notes and urgency stay with the current grocery in either case. Successful promotion keeps its occurrence identity and carted state.

Cancel and Keep as one-time do not promote or create catalog knowledge. A matching name requires choosing the existing item or explicitly creating a distinct item. If the selected catalog item is already needed, both groceries stay intact; the user can view the existing grocery or choose another item. Carted groceries also put Urgent before Normal within their category sections.
