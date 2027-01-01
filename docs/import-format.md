# Import and export format

One JSON file carries a household's contents from the old app to the new one. The old app's last build writes it (Settings → "Export for the new app"); the new app's Import reads it. The fixtures in `Packages/ShoppingKit/Sources/ShoppingFixtures/Resources` are files in this format.

The Swift types are `ExportFile`, `ExportItem` and `ExportListing` in `ShoppingCore`. `ExportFile.decode(_:)` reads a file and `Home.importing(_:)` applies it. Required behaviour is in `openspec/specs/import/spec.md`.

## The file

UTF-8 JSON, one object. Unknown fields are ignored.

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `format` | string | yes | Always `"shopping-export-1"`. A file without it is "not a Shopping export". |
| `stores` | array of strings | yes | Store names, in Settings order. Include stores the old app had archived, as ordinary stores. |
| `categories` | array of strings | yes | Category names, in Settings order. Leave out `Uncategorized`; an item with no category is Uncategorized. |
| `people` | array of strings | yes | Names an item can be assigned to. |
| `items` | array of items | yes | Every catalog item, and every one-time item that is on the list. |

Stores, categories and people are referred to by name. Names are compared ignoring case and surrounding spaces, and a name that appears twice in one array is taken once.

## An item

| Field | Type | Required | Meaning |
| --- | --- | --- | --- |
| `name` | string | yes | The item's name. Catalog names must be unique ignoring case and surrounding spaces. |
| `category` | string | no | A name from `categories`. Absent, `null` or `"Uncategorized"` means Uncategorized. |
| `stores` | array of strings | no | The stores the household buys this at, each a name from `stores`. One store is *Only buy here*. Two or more are *Can buy here*. Absent or empty means Any store, unless `anyStore` is `false`. |
| `anyStore` | boolean | no | The old app's flag. `true` makes the item Any store whatever `stores` holds. `false` with no stores keeps the item restricted: it arrives restricted to `Unknown store`. Absent means `true` exactly when `stores` is absent or empty. |
| `note` | string | no | The item note the catalog remembers. |
| `oneTime` | boolean | no | `true` for a one-time item. It needs `listed`; a one-time item that is not on the list is skipped. One-time items may share a name. Default `false`. |
| `listed` | listing | no | Present when the item is on the list, including when it was in a cart at export. Absent when it is not. |

## A listing

Every field is optional, so `"listed": {}` is an item on the list with no details.

| Field | Type | Meaning |
| --- | --- | --- |
| `quantity` | integer | 1 to 99. Absent or `null` means no quantity. |
| `note` | string | The note for this listing. |
| `urgent` | boolean | Ignored. The old app marked items Urgent; the new app has no urgency. A file may still carry it. |
| `person` | string | A name from `people`. |

## What the old app writes

- Archived stores are written as ordinary stores, and items keep them in `stores`.
- Archived catalog items are left out. Archived categories and people are written only when an exported item still names them.
- The current list is every need that is active, carted or not. Purchase history, past checkouts, cart contents and recently cleared items are not written.
- A remembered need is its catalog item with `listed`. A one-time need that was never promoted is an item with `oneTime: true`, its own category and stores, and `listed`.

## What the import does

- Replaces the Home's stores, categories, people, catalog and list. Keeps the Home's name and members. Every cart ends empty and the undo list is cleared.
- Refuses the whole file, changing nothing, when an item names a store, category or person that is not in the file, when two catalog items share a name, when a name is blank, or when a quantity is outside 1 to 99.

## Example

This is `small.json`, the smallest fixture.

```json
{
 "format": "shopping-export-1",
 "stores": [
  "Costco",
  "Whole Foods"
 ],
 "categories": [
  "Produce",
  "Dairy"
 ],
 "people": [
  "Sam"
 ],
 "items": [
  {
   "name": "Apples",
   "category": "Produce",
   "listed": {
    "quantity": 6
   }
  },
  {
   "name": "Milk",
   "category": "Dairy",
   "note": "whole",
   "listed": {
    "quantity": 2,
    "note": "the big one",
    "urgent": true,
    "person": "Sam"
   }
  },
  {
   "name": "Paper towels",
   "stores": [
    "Costco"
   ],
   "listed": {}
  },
  {
   "name": "Fish",
   "category": "Produce",
   "stores": [
    "Whole Foods"
   ]
  },
  {
   "name": "Butter",
   "category": "Dairy"
  },
  {
   "name": "Coffee",
   "stores": [
    "Costco",
    "Whole Foods"
   ],
   "note": "whole bean"
  }
 ]
}
```
