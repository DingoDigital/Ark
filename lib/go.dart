import 'package:flutter/material.dart';

import 'along.dart' show Along;
import 'ark.dart';
import 'reader/quote.dart';
import 'scripture.dart';
import 'study.dart';

/// Ways to open things from anywhere, without every screen knowing the rest.
class Go extends InheritedWidget {
  const Go({super.key, required this.ark, required this.cite, required this.quote, required this.verse, required this.document, required this.publication, required this.page, required this.sticky, required this.note, required this.newNote, required this.tab, required this.tags, this.folder, this.along, this.front, this.whole, required super.child});
  final Ark ark;

  /// Shows a scripture in the floating box.
  final ValueChanged<Cite> cite;

  /// And a place in a publication.
  final ValueChanged<PubCite> quote;

  /// Either of them, as [Ark.refs] finds them.
  void open(Object to) => switch (to) { final Cite c => cite(c), final PubCite p => quote(p), _ => null };
  final void Function(int book, int chapter, [int? verse]) verse;

  /// [publication] as `Place.publication` has it.
  final void Function(String publication, int document, {int? paragraph}) document;
  final void Function(String publication) publication;
  final void Function(Leaf? page, {String folder, String? id, String under}) page;

  /// A sticky note; for a new one [id], and what to do once it's kept.
  final void Function(Leaf? page, {String folder, String? id, VoidCallback? onKept}) sticky;
  final void Function(Note note) note;
  final VoidCallback newNote;
  final void Function(Tab tab, {bool search}) tab;

  /// Every tag, to change them.
  final VoidCallback tags;

  /// Takes a note or study along, in a small window over every page.
  final ValueChanged<Along>? along;

  /// Brings it to the front if it's this one that was taken along.
  final bool Function(String? id)? front;

  /// The studies in a folder.
  final ValueChanged<String>? folder;

  /// A page with the window to itself, without Ark's own bar.
  final Future<void> Function(Widget page)? whole;

  /// The same for a sheet or dialog, which stands outside the screen it's from.
  /// In a floating box [open] shows a reference in a box of its own.
  static Widget pass(BuildContext context, Widget child, {ValueChanged<Object>? open}) {
    final g = of(context);
    return Go(ark: g.ark, cite: open ?? g.cite, quote: open ?? g.quote, verse: g.verse, document: g.document, publication: g.publication, page: g.page, sticky: g.sticky, note: g.note, newNote: g.newNote, tab: g.tab, tags: g.tags, folder: g.folder, along: g.along, front: g.front, whole: g.whole, child: child);
  }

  static Go? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<Go>();
  static Go of(BuildContext context) => context.getInheritedWidgetOfExactType<Go>()!;
  @override
  bool updateShouldNotify(Go old) => false;
}

enum Tab { home, bible, library, notes, audio, browse, settings }
