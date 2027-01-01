# Decisions

Each entry is one decision the user made, with their words in quotes. Text outside the quotes is a summary of the question, not the user's wording. Add new entries at the end.

## 2026-09-05 · Pull-to-refresh

The user asked for a way to fetch changes on demand: "I'd like pull-to-refresh". The list refreshes on pull and on every return to the foreground.

## 2026-12-25 · Editing someone else's cart

Asked whether an app that offers no control to edit another shopper's cart is acceptable, the user said it "is fine". Each shopper changes only their own cart in the interface. Nothing stronger than that is promised.

## 2026-12-25 · Lost offline edits

Asked whether an offline edit may lose to someone else's later change, the user said that is acceptable "as long as the original state can be restored in the app (e.g. automatically undo a failed action)". This is the reason for Undo and for the notice with Restore.

## 2026-12-25 · One Home

Asked whether more than one Home is used in practice: "no". The app has one Home, with no switching and no device-only Home.

## 2026-12-25 · People

Asked whether assigning a person to a listed item is used: "yes, but not frequently". The person field stays. People management is among the first things cut if time runs short.

## 2026-12-25 · Restart

"let's do the restart." Asked where: "Same repo, new branch". The rewrite lives on `restart`; `main` keeps the old app until cutover.

## 2026-12-25 · No purchase history

"why does purchase history matter? this isn't a history-tracking app; it's a current-state app. I care about what's on the list and in the cart. "check out" is, to my mind, functionally "delete carted items". inclined toward option 1 plus removing the concept of purchase history." Checkout removes carted items from the list. Nothing lists past purchases.

## 2026-12-25 · Scope: iPhone, Watch, Shortcuts

"iphone, watch, shortcuts. category suggestions aren't great and siri is bad." The household switches to the new app when all three work. Category suggestions and spoken-item parsing are not rebuilt.

## 2026-12-25 · Process

Asked whether to replace the old process rules (drop OpenSpec and milestone branches, issue PRs straight into `restart`): "start fresh, but use openspec. you can build the specs from our designs and the current app." Guidance and docs start fresh and OpenSpec stays, with new specs. Dropping milestone branches and merging issue PRs into `restart` is the orchestrator's reading of "start fresh"; the user did not say it in those words.

## 2026-12-25 · Minimum OS

Asked whether all household devices run iOS 26 and watchOS 26: "Yes, all on 26+". The floor is iOS 26 and watchOS 26.

## 2026-12-25 · Bundle ID

Asked whether the new app returns to the old bundle ID at cutover: "Keep the new ID". The new app's identifier is permanent and the old app is deleted by hand at cutover. The identifier itself is to be decided in SHOPPING-553.

## 2026-12-25 · Design approved

Asked to approve the design (CKSyncEngine with a JSON file, a notice with Restore when someone's change replaces yours, "last bought by whom, when" kept on an item until its next checkout, shortcuts as two quick actions plus two Shortcuts actions): "Approve, start the spike". The design is [design.md](design.md).

## 2026-12-25 · One local file for the Home and the undo list (orchestrator's choice)

Not a user decision; the user has not been asked. A review found that with two files a save could write the Home and then fail on the undo list, so the app said the change "was undone" and showed it again after a relaunch. That breaks the user's condition for a lost change, that "the original state can be restored in the app". The orchestrator chose to keep the Home and the undo list in one file, `home.json`, written atomically (SHOPPING-565). It is one persistent file fewer than the approved design, so the escalation rule was not triggered.

## 2026-12-26 · First use: icons, no Undo button, no urgency, no hint text

After first using the rewritten app from TestFlight, the user said: "list/cart should be icons. undo doesn't need to be visible without an option (and should be an icon if visible, not text). we don't need urgency. I don't have a way to import from the old app. once I added something and deleted it, I have an undo option visible everywhere which is bad UX. not clear to me that I need undo at all tbh. no eyebrows."

Asked what "no eyebrows" meant: "by eyebrows, I mean the subheadings with AI slop. also the little hint text bits, like \"Type below to add something\" and \"Items you add to the list are kept here\" and \"Shares this run's log. Nothing is sent unless you share it.\""

SHOPPING-568 makes the list and cart switch two icons, removes urgency, removes the Undo button and removes the explanatory text. Not the user's decisions, and changeable: the orchestrator chose to keep one Undo icon in the cart right after a checkout, because a checkout takes many items off the list in one tap with no confirmation, and to keep the undo list itself, which Restore and the rollback of a failed save read.

## 2026-12-26 · Minimalism pass

On the build with the look and feel pass, the user said: "this is *dramatically* better UX. UI is a bit clunky and dense. can we run a minimalism design pass with a few fable agents? I love the use of swift UI primitives and, again, UX speed and clarity is great." And: "small comment: notes appear to be doubled. I have an item with \"{note} - {note}\" underneath it in the list".

SHOPPING-571 is that pass and the fix for the note. The user asked for the pass and chose none of its details. Three reviewers proposed changes independently and one worker combined them; every choice is theirs and changeable: rows print a store only for a restricted item, the store and category filters are one menu in the navigation bar, the add bar's options are one menu in the field, catalog rows leave out a listing's details, lists are plain, and stores are one menu row in the forms.

## 2026-12-26 · No padlock on rows

Shown the minimalism pass in progress, where a row prints a store only for a restricted item, the user said: "also we don't need a lock icon with what we're showing for the store list now". SHOPPING-571 removes the padlock from list, cart and catalog rows. The orchestrator read this as every row of the iPhone app; the Watch row's padlock, in a spec for an app not built yet, is left as it is.

## 2026-12-27 · Whether a store needs a visit

The user said: "one thing that was helpful in the previous app version was having a count of exclusive/available items at each store. helped me to see at a glance whether I needed to go to a certain store. can you send a couple of agents to redesign that given the outcome I'm looking for (a way to know whether I need to go to a store)?"

SHOPPING-572 is that redesign. The user asked for the outcome and chose none of its details. Two designers proposed designs independently and one worker combined them; every choice is theirs and changeable: the figures sit under each store's name in the filter menu and nowhere else, as `3 only here` and `1 here or elsewhere`; `Any store` items count at no store, which drops the old app's second figure; an item in anyone's cart does not count, where the old app left out only the shopper's own cart; a store with nothing to buy is a bare name.

## 2026-12-27 · Store figures: icons, not words

On the build that shows `1 only here` and `1 here or elsewhere` under each store in the filter menu, the user said: "I don't like how many words you've added. can we do this with icons? I didn't love the locked/unlocked padlock for this, but icons > words."

SHOPPING-573 draws each figure as a mark and its number. The user asked for icons in place of words and chose none of the details. The orchestrator chose the circle pair, filled for only here and hollow for here or elsewhere (`● 3   ○ 1`), on one line, with what is counted left as it was and the words kept for VoiceOver. The worker found that the system's menu drops an SF Symbol placed under a row's name and does not draw a row's one symbol at the accessibility text sizes, so the marks are characters.

## 2026-12-27 · Sync and sharing, built straight into the app

Shown the rewritten app, the user said: "looks good to me. watch app? home sharing".

Asked how to get to sync, he picked the option worded: "Straight into the app: Skip the cabled probe. Build sync, sharing and the Watch app in the real app and test them through TestFlight, as you have been. [...] Cost: TestFlight uses CloudKit's Production environment, where record types and fields can be added but never removed, so a schema mistake stays forever."

Asked whether three things may be registered on his Apple developer account, he picked: "Yes, with these names: Container iCloud.com.mggarofalo.milkandbananas, Watch bundle ID com.mggarofalo.milkandbananas.watchkitapp, and the capabilities [iCloud, push and share-link] on both."

The spike of design.md §12 is therefore not run, and what it was to measure is first seen on the user's phone. SHOPPING-575 is the sync core. Because the schema is permanent, it is written out for review in [sync-schema.md](sync-schema.md) before anyone deploys it. Everything in that schema and in the merge rule is the worker's or the orchestrator's choice; the user chose the route and the names.

## 2026-12-27 · What a joiner brings, encryption, and who invites

Asked "When someone joins your Home and their copy of the new app already has items in it, what should happen to those items?", the user said: "merge (deduplicate names and merge store arrays, drop their category)".

Asked whether the list's text should be end-to-end encrypted in iCloud, he chose: "No, plain". Asked who invites and removes, he chose: "Only you, the owner (as built)".

SHOPPING-578 builds the merge. An item both sides have, by name, is one item: it keeps the Home's category and can be bought at the stores of both, and a store both sides have is one store. The orchestrator read "drop their category" to also mean that the joiner's categories are not added to the Home, so an item only the joiner had arrives uncategorized; that half was wrong, and he corrected it on 2026-12-28 (below). The worker's limits, changeable: names match as record names do, by the name a thing was created under, so an item or store renamed on either side since does not match and arrives as a second one; and the stores of both are also what two phones get when each creates the same item offline.

## 2026-12-27 · Watch app

After the store figures, the user said: "looks good to me. watch app? home sharing". Asked how to get to sync, he chose the option worded "Straight into the app: Skip the cabled probe. Build sync, sharing and the Watch app in the real app and test them through TestFlight, as you have been." Asked whether the Watch bundle ID may be registered, he chose "Yes, with these names", among them "Watch bundle ID com.mggarofalo.milkandbananas.watchkitapp".

SHOPPING-576 builds the Watch screens on a Home file on the Watch, before sync exists. The user chose none of the details. The orchestrator's choices, changeable: a separate scheme, with the Watch app not yet embedded in the iPhone app, so the iPhone's TestFlight build is untouched; no padlock on Watch rows, extending what the user said of the iPhone's rows; Undo as on the iPhone, an icon right after a checkout; a short title and nothing else with no Home. The worker's choices, changeable: a tap anywhere on a row carts or uncarts; every detail of an item is on its row, so there is no item screen; the store picker is a screen behind a storefront icon and the bar's title is the chosen store; the Watch does not show the store figures, the one-time marking or a quantity stepper.

## 2026-12-28 · A joiner's categories come along

Asked whether "drop their category" also meant that the joiner's categories are not added to the Home, the user said: "no, I meant when merging items use the target category and ignore the source category. new categories can be added (but with a warning)."

SHOPPING-580 corrects the merge. An item both sides have keeps the Home's category; an item only the joiner had keeps its own; a joiner's category with the same name as one of the Home's is that category, and one the Home lacks is added. The orchestrator's choices, changeable: new categories go after the Home's own, and "with a warning" is one notice at the top of the joiner's list after the join, naming what was added (`Added categories: Bakery, Pets`), which stays until dismissed, with no alert and nothing asked before joining. The worker's choices, changeable: the Home's category stays on a matched item even when the Home's copy has none; the same holds for an item two phones of one Home each created offline; and a joining phone sends nothing until it has fetched the Home once.

## 2026-12-29 · A tap in the cart, and cancelling an invitation

After using the first build with sharing on his phone, the user said: "small issue: on the phone cart, tapping an item shows quantity (why?) and the row contents reflow to exceed the bounds of the container." Offered three options, the first worded "Tap takes the item back out of the cart. It matches the Watch, where one tap in the cart uncarts, and mirrors the list, where one tap carts. Quantity stays editable from the item's editor. The swipe 'Back to list' action becomes redundant and goes.", he said: "option 1. and yes, invite opened the share sheet with a link and swipe offered cancellation (clean up the duplicated text and UX of invitation cancellation btw please)."

SHOPPING-581 builds both. A tap on a cart row takes the item out of the cart; the stepper and the `Back to list` swipes are gone. The option's words "Quantity stays editable from the item's editor" hold only for an item on the list: the editor opens from a list row, and a carted item is not on my list, so nothing changes a quantity while the item is in my cart. The orchestrator's reading of "clean up the duplicated text and UX", changeable: the swipe on an invited person's row cancels the invitation at once, with no confirmation, because nobody has accepted it; removing a member and leaving still ask, with one destructive button and no title above it.

## 2026-12-30 · Shortcuts before the switch

Asked whether the switch from the old app should wait for Shortcuts, which were not built, the user chose: "Build Shortcuts first". On the old app and the icon he said: "I'd like to deprecate 1, use 2 going forward, fix icons/names, etc."

SHOPPING-582 builds the two quick actions and the two Shortcuts actions, and makes the plain icon the app's icon again; the numbered one, asked for earlier with "we'll change it back later", is gone. The user chose none of the details. The orchestrator's choices, changeable: `Add item` in Shortcuts takes the item's name and adds it without opening the app, as the add field's Return does, and answers in a few words; `Search catalog` takes text and opens the catalog on it; both are offered in Shortcuts and Spotlight with no setup. That changes the spec written from the approved design, in which both actions only opened the app. The worker's choices, changeable: the quick actions stay `Add item` and `Search catalog`, as the spec and the old app have them, where the orchestrator proposed `Add item` and `My cart` without knowing the spec named them; `Search catalog`'s text is optional; "siri is bad" is kept as a rule that a name is used whole, with nothing worked out from what was said.

## 2026-12-31 · iPad

Seeing the iPhone app scaled up on his iPad with an empty list, the user asked: "why aren't my list and catalog syncing to my ipad?" and then said: "fix and add ipad layout support".

SHOPPING-583 is the fix and SHOPPING-584 the layout. This overrides the brief's earlier "Not doing: iPad", which was the orchestrator's reading of "iphone, watch, shortcuts". The user chose none of the details. The orchestrator's choices, changeable: a universal app that adapts by what the system gives, not a second interface; every orientation and a resizable window on iPad; one window; the iPhone unchanged. Two reviewers proposed the layout independently and a third combined them; their choices and the worker's, changeable: rows, forms and the bars under them keep to one centred column 700 points wide; the list and cart switch moves to the leading edge of a wide window's bar; the listed item's editor is a full sheet on a wide window; the tabs stay the system's top bar, with no sidebar and no split view; no context menus or keyboard shortcuts were added.

## 2026-12-31 · A second device finds the Home

The user asked: "why aren't my list and catalog syncing to my ipad?" Only the Watch app looked for the Home an iCloud account already has; the iPhone app, which is also the iPad's, started each new device on a list of its own. Told that, he said: "fix and add ipad layout support".

SHOPPING-583 is the fix; the layout is SHOPPING-584. He chose none of the details. The orchestrator's choices, changeable: a device in no Home looks at launch and at each return to the foreground, without holding up the list or the keyboard and with no spinner; what was typed on the device before the Home is found is merged by the rule he gave for a joiner ("when merging items use the target category and ignore the source category. new categories can be added (but with a warning)"), with the same one notice; the device is the member the account already is and is not asked; `Create Home` on an account that has a Home goes into that Home; signed out, offline or failing, the app says nothing and looks again next time. The worker's choices, changeable: any Home that was already in iCloud is adopted with the joiner's hold on sends, the owner's own second device included, and the device's undo list is cleared then, as a joiner's is; the Home and member names typed into `Create Home` are not used when the account turns out to have a Home; when an account owns one Home and has joined another, the one it owns is taken, as before.
