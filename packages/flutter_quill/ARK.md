# flutter_quill, with one thing added

A copy of flutter_quill 11.6.0 (MIT, see `LICENSE`), without its examples and
tests. Ark needs words that flow around a picture that lies anywhere on the
page, which the original can't do and offers no way to add.

What's Ark's own is in `lib/src/editor/widgets/flow.dart`. The rest is as it
came, except for lines marked `// Ark:`. Without a `FlowScope` around the
editor these things are different: words that replace everything ("Select all", then
typing) no longer get lost (`replaceText`, `test/words_test.dart`).

And at a desk (`test/desk_write_test.dart`):
- Backspace at the start of a line with a bullet, number or tick takes that first (`takeSign`).
- Dragging over words gives the editor the keyboard; Copy in the menu leaves them marked.
- Bold, colour and the like never come from the line above. Enter takes along what
  the buttons show, an emptied line keeps it, and nothing else does (`collectStyle`,
  `PreserveInlineStylesRule`, `keep` in the controller).
- A third tap or click takes the whole line (`onTripleTapDown`, `selectParagraph`).

- Tab puts in a tab that's as wide as one (`tabbed`, `_plainTab`), Shift+Tab takes it
  away, and over several lines they move them in and out.
- Dots or words further in under "1." don't end the count: "2." follows (`_buildChildren` in both).
- Enter after a question (`list: ask`) gives a plain line for the answer (`PreserveBlockStyleOnInsertRule`).

To take a newer version: copy its `lib`, then bring over `flow.dart` and the
marked lines (`grep -rn "// Ark:" lib`).
