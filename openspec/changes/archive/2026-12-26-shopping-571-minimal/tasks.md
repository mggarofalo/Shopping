## 1. Rows

- [x] 1.1 ShoppingKit: `Row.notes` gives a shared note once, `Row.storeRestricted`, catalog rows without listing details, with package tests
- [x] 1.2 `ItemRow` draws the store summary for restricted items only and reads `Any store` to VoiceOver; update the UI tests

- [x] 1.3 Remove the padlock from rows and `Row.padlock` from ShoppingKit; update the package and UI tests

## 2. Fewer bands

- [x] 2.1 The store selection and category filter become one navigation-bar menu on the list and In my cart; update the UI tests
- [x] 2.2 The add bar's category, stores and one-time options become one menu at the end of the field; the field, its focus and Return are untouched
- [x] 2.3 A UI test that search on the list opens, narrows and closes

## 3. Appearance

- [x] 3.1 Full-width rows with no card around a category on the list, In my cart and the catalog; a quiet leading circle
- [x] 3.2 Stores as one menu row in the row editor and the item form; fewer form sections; the system's close and confirm buttons

## 4. Checks

- [x] 4.1 Package tests, UI tests, Debug and Release builds, `openspec validate --all --strict`, the responsiveness measurements, before and after screenshots in light, dark and the largest text
