## 1. Report what an editor save did

- [x] 1.1 `GroceryEditorView` reports each save as added catalog item, added one-time, edited or moved out of the cart; `PendingSavedNeed.editorSave` donates only an added catalog item. Tests: a new one-time save and an editor cart move do not donate; a new catalog item save still does
