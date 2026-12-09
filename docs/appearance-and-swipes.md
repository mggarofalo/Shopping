# Appearance and swipe update

SHOPPING-51 moves Catalog filters into the grouped scrolling list. A 12-point
section gap separates filters from item cards, with adaptive grouped surfaces
in light and dark mode. Filters scroll away at accessibility text sizes so
rows have room to become fully visible. Empty-state actions scroll too.

SHOPPING-52 added a Remove swipe action to Groceries and In cart. The cart
action (`In cart`, or `Remove from cart` in a cart list) stays first and keeps
the full swipe. Remove now takes effect without confirmation, using the
captured occurrence, revision, household and list, and offers Undo for 10
seconds; Recently cleared restores the same occurrence later. Catalog data and
newer changes remain protected. The `grocery-list` spec owns these actions.

Catalog offers Archive and Restore swipe actions; they apply at once, without
confirmation (`catalog` spec).
Archiving hides the remembered item without removing current groceries or
saved purchase details. The Archived items filter exposes restoration.

The appearance checks capture Groceries, Catalog, Settings, and grocery and
catalog editors/filters in light and dark mode at standard and accessibility
XXXL text sizes. Focused swipe checks cover
immediate Undo, durable relaunch recovery, catalog restoration, and the
existing full-swipe cart behavior.
