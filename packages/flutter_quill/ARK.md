# flutter_quill, with one thing added

A copy of flutter_quill 11.6.0 (MIT, see `LICENSE`), without its examples and
tests. Ark needs words that flow around a picture that lies anywhere on the
page, which the original can't do and offers no way to add.

What's Ark's own is in `lib/src/editor/widgets/flow.dart`. The rest is as it
came, except for lines marked `// Ark:`. Without a `FlowScope` around the
editor only one thing is different: words that replace everything ("Select all", then
typing) no longer get lost (`replaceText`, `test/words_test.dart`).

To take a newer version: copy its `lib`, then bring over `flow.dart` and the
marked lines (`grep -rn "// Ark:" lib`).
