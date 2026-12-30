import 'package:flutter/material.dart';

import 'ark.dart';
import 'scripture.dart';
import 'study.dart';

/// Ways to open things from anywhere, without every screen knowing the rest.
class Go extends InheritedWidget {
  const Go({super.key, required this.ark, required this.cite, required this.verse, required this.document, required this.publication, required this.page, required this.sticky, required this.note, required this.newNote, required this.tab, required super.child});
  final Ark ark;

  /// Shows a scripture in the floating box.
  final ValueChanged<Cite> cite;
  final void Function(int book, int chapter, [int? verse]) verse;

  /// [publication] as `Place.publication` has it.
  final void Function(String publication, int document, {int? paragraph}) document;
  final void Function(String publication) publication;
  final void Function(Leaf? page, {String folder, String? id, String under}) page;
  final void Function(Leaf? page, {String folder}) sticky;
  final void Function(Note note) note;
  final VoidCallback newNote;
  final void Function(Tab tab, {bool search}) tab;

  static Go? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<Go>();
  static Go of(BuildContext context) => context.getInheritedWidgetOfExactType<Go>()!;
  @override
  bool updateShouldNotify(Go old) => false;
}

enum Tab { home, bible, library, notes, audio, browse, settings }
