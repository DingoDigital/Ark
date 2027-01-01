import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';

import 'ark.dart';
import 'audio.dart' show clock;
import 'go.dart';
import 'jw/backup.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';

/// Opens what was tapped in a playlist: a picture as large as the screen, with
/// the list's other pictures beside it; of anything that plays, where to.
void openItem(BuildContext context, Ark ark, List<PlaylistItem> all, PlaylistItem i) {
  final go = Go.of(context), at = i.at;
  if (i.isPicture) {
    final pictures = [for (final p in all) if (p.isPicture) p];
    openPictures(context, ark, pictures, pictures.indexOf(i));
  } else if (i.isVideo || i.isAudio) {
    lift<void>(context: context, width: 460, builder: (context) => _Plays(ark: ark, item: i));
  } else if (at?.symbol == null) {
    say(context, i.trouble ?? 'Ark doesn\'t know what this is. It opens in JW Library.');
  } else if (at!.isBible) {
    go.verse(at.book!, at.chapter ?? 1);
  } else {
    at.document == null ? go.publication(at.publication) : go.document(at.publication, at.document!);
  }
}

void openPictures(BuildContext context, Ark ark, List<PlaylistItem> all, int first, {Future<Uint8List?> Function(PlaylistItem)? get}) => Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: takes(context, 220),
      pageBuilder: (context, _, _) => Pictures(ark: ark, all: all, first: first, get: get),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));

/// A playlist's pictures, one at a time.
class Pictures extends StatefulWidget {
  const Pictures({super.key, required this.ark, required this.all, required this.first, this.get});

  /// Where a picture comes from, if it's not a playlist's.
  final Future<Uint8List?> Function(PlaylistItem)? get;
  final Ark ark;
  final List<PlaylistItem> all;
  final int first;
  @override
  State<Pictures> createState() => _PicturesState();
}

class _PicturesState extends State<Pictures> {
  late final _pages = PageController(initialPage: widget.first);
  late int _at = widget.first;
  final _size = TransformationController();
  final _got = <int, Future<Uint8List?>>{};
  bool _large = false;

  @override
  void initState() {
    super.initState();
    _near();
    _size.addListener(() {
      final large = _size.value.getMaxScaleOnAxis() > 1.02;
      if (large != _large) setState(() => _large = large);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _size.dispose();
    super.dispose();
  }

  /// Those on either side come along, so turning doesn't wait.
  void _near() {
    for (final n in [_at, _at + 1, _at - 1]) {
      if (n >= 0 && n < widget.all.length) _picture(n).ignore();
    }
    _got.removeWhere((n, _) => (n - _at).abs() > 2);
  }

  Future<Uint8List?> _picture(int n) => _got[n] ??= widget.get?.call(widget.all[n]) ?? widget.ark.media(widget.all[n].file!);

  void _go(int by) {
    final to = _at + by;
    if (to < 0 || to >= widget.all.length) return;
    still(context) ? _pages.jumpToPage(to) : _pages.animateToPage(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  Future<void> _save() async {
    try {
      final b = await _picture(_at);
      if (b == null) return;
      if (await widget.ark.native.save(widget.all[_at].fileName, b) && mounted) say(context, 'Saved.');
    } catch (_) {
      if (mounted) say(context, 'That couldn\'t be saved.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.all, it = all[_at], wide = MediaQuery.sizeOf(context).width >= 720;
    Widget round(IconData i, String name, VoidCallback? tap) => IconButton(tooltip: name, onPressed: tap, icon: Icon(i), style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white, disabledForegroundColor: Colors.white30));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context),
      },
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.black,
          child: Stack(children: [
            Positioned.fill(
              child: PageView.builder(
                controller: _pages,
                // Made larger, a finger moves the picture, not the page.
                physics: _large ? const NeverScrollableScrollPhysics() : null,
                itemCount: all.length,
                onPageChanged: (n) => setState(() {
                  _at = n;
                  _near();
                  _size.value = Matrix4.identity();
                }),
                itemBuilder: (context, n) => InteractiveViewer(
                  transformationController: n == _at ? _size : null,
                  maxScale: 8,
                  child: Center(
                    child: FutureBuilder(
                      future: _picture(n),
                      builder: (context, got) {
                        if (got.connectionState != ConnectionState.done) return const SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3));
                        final wrong = Padding(padding: const EdgeInsets.all(30), child: Text(got.hasData ? 'This kind of picture can\'t be shown here. It can be saved.' : '${all[n].trouble ?? 'This picture isn\'t on this device yet'}.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.45, color: Colors.white70)));
                        return got.data == null ? wrong : SizedBox.expand(child: Image.memory(got.data!, fit: BoxFit.contain, semanticLabel: all[n].name, errorBuilder: (_, _, _) => Center(child: wrong)));
                      },
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  round(Icons.close_rounded, 'Close', () => Navigator.pop(context)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      heightFactor: 1, // no taller, or it would lie over the picture
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
                          child: Text(all.length > 1 ? '${it.name}  ${_at + 1} of ${all.length}' : it.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  round(Icons.save_alt_rounded, 'Save this picture', _save),
                ]),
              ),
            ),
            if (wide && all.length > 1) ...[
              Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.all(10), child: round(Icons.chevron_left_rounded, 'The one before', _at == 0 ? null : () => _go(-1)))),
              Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.all(10), child: round(Icons.chevron_right_rounded, 'The next one', _at == all.length - 1 ? null : () => _go(1)))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// A video or a recording: Ark doesn't play it, but says where it does.
class _Plays extends StatelessWidget {
  const _Plays({required this.ark, required this.item});
  final Ark ark;
  final PlaylistItem item;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), i = item, what = i.isVideo ? 'Video' : 'Audio', link = i.link;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (i.cover != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 240), child: AspectRatio(aspectRatio: 16 / 9, child: Cover(ark: ark, hash: i.cover!, sign: ColoredBox(color: look.some)))),
              ),
            ),
          Text(i.name, style: TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w800, color: look.ink)),
          const SizedBox(height: 4),
          Text(i.length == null ? what : '$what, ${clock(i.length!)}', style: TextStyle(fontSize: 15, color: look.quiet)),
          const SizedBox(height: 16),
          if (link != null)
            FilledButton.icon(
              icon: Icon(i.isVideo ? Icons.play_arrow_rounded : Icons.headphones_rounded),
              label: Text(i.isVideo ? 'Watch on jw.org' : 'Listen on jw.org'),
              onPressed: () async {
                final nav = Navigator.of(context), opened = await ark.native.site(link).onError((_, _) => false);
                if (opened) return nav.pop();
                if (context.mounted) say(context, 'No browser opened. Is one installed?');
              },
            )
          else ...[
            Text(i.trouble != null ? '${i.trouble}.' : 'This is a file of your own, so it isn\'t on jw.org. It plays in JW Library, or save it to play it elsewhere.', style: TextStyle(fontSize: 15, height: 1.45, color: look.ink)),
            const SizedBox(height: 14),
            if (i.trouble == null && i.file != null)
              FilledButton.icon(
                icon: const Icon(Icons.save_alt_rounded, size: 20),
                label: const Text('Save the file'),
                onPressed: () async {
                  try {
                    final b = await ark.media(i.file!);
                    if (b != null && await ark.native.save(i.fileName, b) && context.mounted) Navigator.pop(context);
                  } catch (_) {
                    if (context.mounted) say(context, 'That couldn\'t be saved.');
                  }
                },
              ),
          ],
        ]),
      ),
    );
  }
}

/// The little picture of something in a playlist, or [sign] while it isn't here.
class Cover extends StatefulWidget {
  const Cover({super.key, required this.ark, required this.hash, required this.sign, this.wide});
  final Ark ark;
  final String hash;
  final Widget sign;
  final int? wide;
  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  late var _coming = widget.ark.coverOf(widget.hash);
  late var _in = widget.ark.filesIn;

  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    // Another one, or files came in since.
    if (old.hash == widget.hash && _in == widget.ark.filesIn) return;
    _in = widget.ark.filesIn;
    _coming = widget.ark.coverOf(widget.hash);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: _coming,
        builder: (_, got) => got.data == null ? widget.sign : Image.memory(got.data!, fit: BoxFit.cover, cacheWidth: widget.wide, gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => widget.sign),
      );
}
