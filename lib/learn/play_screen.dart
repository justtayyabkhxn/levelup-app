// Play: SUBJECT and TOPIC dropdowns over a grid of the 7 game types. Rounds
// load here, so a thin or offline topic never opens an empty game.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../kit.dart';
import '../pixel.dart';
import '../store.dart';
import 'rounds.dart';
import 'types.dart';

const notEnoughCopy = 'Not enough questions yet';

class PlayScreen extends StatefulWidget {
  /// Preselects a subject (Home's quick tiles); otherwise the last pick.
  final String? subject;
  final Api? api;
  const PlayScreen({super.key, this.subject, this.api});
  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

void _buzz() {
  if (Store.haptics) HapticFeedback.selectionClick();
}

final _arrowDown = Sprite.rows(['ooooooo', '.ooooo.', '..ooo..', '...o...']);

class _PlayScreenState extends State<PlayScreen> {
  late String _subject;
  late String _topic;
  List<CatalogTopic> _topics = [];
  Catalog? _cat;
  String? _msg;
  bool _busy = false;
  Api get _api => widget.api ?? Api.i;

  @override
  void initState() {
    super.initState();
    final last = Store.lastSubject;
    final s = widget.subject ?? last;
    _subject = subjects.any((e) => e.$1 == s) ? s! : 'maths';
    _topic = _subject == last ? Store.lastTopic ?? 'all' : 'all';
    _load();
  }

  Future<void> _load() async {
    final key = (_subject, _topic);
    try {
      final c = await _api.catalog(_subject, topic: _topic);
      if (!mounted || key != (_subject, _topic)) return;
      setState(() {
        _cat = c;
        _topics = c.topics;
      });
    } catch (e) {
      if (!mounted || key != (_subject, _topic)) return;
      if (e is ApiError && e.code == 'bad_topic' && _topic != 'all') {
        _choose(topic: 'all'); // the remembered topic is gone
        return;
      }
      setState(() => _msg = _copy(e));
    }
  }

  void _choose({String? subject, String? topic}) {
    setState(() {
      if (subject != null && subject != _subject) {
        _subject = subject;
        _topic = 'all';
        _topics = [];
      }
      if (topic != null) _topic = topic;
      _cat = null;
      _msg = null;
    });
    Store.lastSubject = _subject;
    Store.lastTopic = _topic;
    _load();
  }

  static String _copy(Object e) => e is ApiError && e.status == 0
      ? 'Connect to the internet once to download questions'
      : e is ApiError && e.code == 'not_enough'
          ? '$notEnoughCopy for this topic. Try another one.'
          : 'Could not load questions. Try again later.';

  Future<void> _play(TypeInfo t) async {
    if (_busy) return;
    _buzz();
    setState(() {
      _busy = true;
      _msg = null;
    });
    List<Round> rounds = [];
    String? msg;
    try {
      rounds = await _api.rounds(_subject, _topic, t.id);
      if (rounds.isEmpty) msg = _copy(const ApiError(404, 'not_enough'));
    } catch (e) {
      msg = _copy(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = msg;
      if (msg == null) Store.lastType = t.id; // only a game that really opens
    });
    if (msg != null) return;
    await Navigator.push(context, PixelRoute((_) => GameShell(gameFor(_subject, t, rounds))));
    if (mounted) setState(() {}); // refresh bests
  }

  Future<String?> _pickFrom(String title, List<(String, String)> items, String selected) {
    _buzz();
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.ink,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: pixelText(18)),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final (id, label) in items)
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx, id),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      color: id == selected ? C.blue : C.ink2,
                      child: Text(label, style: pixelText(15)),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _dropdown(String key, String label, String value, VoidCallback onTap) => GestureDetector(
        key: Key(key),
        onTap: onTap,
        child: Container(
          color: C.ink2,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: pixelText(10, C.orange)),
                const SizedBox(height: 4),
                Text(value, style: pixelText(16), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            PixelArt(_arrowDown, size: 14, build: false),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final subjectName = subjects.firstWhere((e) => e.$1 == _subject).$2;
    final topicItems = [
      ('all', 'All topics'),
      // generated Maths topics come with the server's 999 sentinel: no real count to show
      for (final t in _topics) (t.id, t.count >= 999 ? t.name : '${t.name} (${t.count})'),
    ];
    final topicName =
        topicItems.firstWhere((e) => e.$1 == _topic, orElse: () => ('all', 'All topics')).$2;
    final cat = _cat;
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
            child: Row(children: [
              IconButton(
                  onPressed: () => Navigator.pop(context), icon: PixelArt(arrowArt, size: 22, build: false)),
              Text('PLAY', style: pixelText(20)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _dropdown('subject', 'SUBJECT', subjectName, () async {
                final s = await _pickFrom('SUBJECT', subjects, _subject);
                if (s != null && mounted) _choose(subject: s);
              }),
              const SizedBox(height: 8),
              _dropdown('topic', 'TOPIC', topicName, () async {
                final t = await _pickFrom('TOPIC', topicItems, _topic);
                if (t != null && t != _topic && mounted) _choose(topic: t);
              }),
              if (_msg != null) ...[
                const SizedBox(height: 10),
                Text(_msg!, style: pixelText(12, C.orange, false)),
                if (cat == null) ...[
                  // the catalog itself failed: the tiles cannot load without it
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PixelButton('RETRY', key: const Key('retry'), size: 13, onTap: _choose),
                  ),
                ],
              ],
            ]),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: types.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .86),
              itemBuilder: (_, i) {
                final t = types[i];
                final best = Store.best('$_subject:${t.id}');
                // a type missing from the catalog counts as unavailable
                final (sub, on) = cat == null
                    ? ('…', false)
                    : cat.types[t.id] != true
                        ? (notEnoughCopy, false)
                        : (best > 0 ? 'BEST $best' : 'NEW', true);
                return PlayTile(
                  key: Key('type-${t.id}'),
                  name: t.name,
                  sub: sub,
                  icon: t.icon,
                  light: i.isEven,
                  selected: t.id == Store.lastType,
                  onTap: on ? () => _play(t) : null, // _play ignores taps while one loads
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

/// A big pixel tile: icon, name, one line below. Greyed and inert without [onTap].
class PlayTile extends StatefulWidget {
  final String name, sub;
  final Sprite icon;
  final bool light, selected;
  final VoidCallback? onTap;
  const PlayTile(
      {super.key,
      required this.name,
      required this.sub,
      required this.icon,
      required this.light,
      this.selected = false,
      this.onTap});
  @override
  State<PlayTile> createState() => _PlayTileState();
}

class _PlayTileState extends State<PlayTile> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final light = widget.light;
    final bg = !on ? C.ink2 : (light ? C.white : C.orange);
    return GestureDetector(
      onTapDown: on ? (_) => setState(() => _down = true) : null,
      onTapCancel: on ? () => setState(() => _down = false) : null,
      onTapUp: on
          ? (_) {
              setState(() => _down = false);
              widget.onTap!();
            }
          : null,
      child: AnimatedScale(
        scale: _down ? .94 : 1,
        duration: const Duration(milliseconds: 90),
        child: Container(
          decoration: BoxDecoration(
              color: bg, border: widget.selected ? Border.all(color: C.blue, width: 3) : null),
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Center(
                child: AnimatedSlide(
                  offset: Offset(0, _down ? .06 : 0),
                  duration: const Duration(milliseconds: 90),
                  child: LayoutBuilder(
                    builder: (_, bc) => PixelArt(on ? widget.icon : widget.icon.tint(C.line),
                        size: min(bc.maxWidth, bc.maxHeight) * .58, invert: on && !light, fps: 3),
                  ),
                ),
              ),
            ),
            Text(widget.name.toUpperCase(), style: pixelText(15, on ? C.ink : Colors.white38)),
            const SizedBox(height: 2),
            Text(widget.sub,
                style: pixelText(10, !on ? Colors.white38 : (light ? C.orange : C.white), false)),
          ]),
        ),
      ),
    );
  }
}
