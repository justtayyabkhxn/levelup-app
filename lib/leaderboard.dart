// Class leaderboard: WEEK / MONTH, reset countdown, top 50 with crowns for the
// podium, my row highlighted (or pinned at the bottom when outside the top 50).
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'pixel.dart';
import 'save_progress.dart';
import 'sound.dart';
import 'store.dart';

final crownArt =
    Sprite.rows(['o..o..o', 'oo.o.oo', 'ooooooo', 'ooooooo']).tint(const Color(0xFFFEDD5E));

class LeaderboardPage extends StatefulWidget {
  final Api? api;
  const LeaderboardPage({super.key, this.api});
  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  String _period = 'week';
  Board? _board;
  String? _msg;
  Timer? _tick;
  Api get _api => widget.api ?? Api.i;

  @override
  void initState() {
    super.initState();
    Sfx.music('results');
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final b = _board;
      // the period just ended: fetch the new one (once per ended board)
      if (b != null && b.endsAt != _refetchedFor && !b.endsAt.isAfter(DateTime.now())) {
        _refetchedFor = b.endsAt;
        _load();
      } else {
        setState(() {});
      }
    });
  }

  DateTime? _refetchedFor;

  @override
  void dispose() {
    _tick?.cancel();
    Sfx.music('home');
    super.dispose();
  }

  Future<void> _load() async {
    final period = _period;
    setState(() {
      _board = null;
      _msg = null;
    });
    try {
      final b = await _api.leaderboard(period);
      if (mounted && period == _period) setState(() => _board = b);
    } catch (e) {
      if (!mounted || period != _period) return;
      setState(() => _msg = e is ApiError && e.status > 0
          ? "Couldn't load the leaderboard. Try again."
          : "You're offline. Connect to the internet to see the leaderboard.");
    }
  }

  void _pick(String p) {
    if (p == _period) return;
    _period = p;
    _load();
  }

  static String _left(DateTime end) {
    final d = end.difference(DateTime.now());
    if (d.isNegative) return '0D 00:00:00';
    String two(int n) => '$n'.padLeft(2, '0');
    return '${d.inDays}D ${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final b = _board;
    final prof = Store.profile;
    final pinned = b != null && b.myRank != null && b.rows.every((r) => r.rank != b.myRank);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
            child: Row(children: [
              IconButton(
                  onPressed: () => Navigator.pop(context), icon: PixelArt(arrowArt, size: 22, build: false)),
              Expanded(child: Text('LEADERBOARD', style: pixelText(18))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              for (final p in ['week', 'month']) ...[
                PixelButton(p.toUpperCase(),
                    size: 12, color: p == _period ? C.blue : C.ink2, onTap: () => _pick(p)),
                const SizedBox(width: 8),
              ],
              const Spacer(),
              if (b != null)
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('RESETS IN', style: pixelText(9, Colors.white54, false)),
                  Text(_left(b.endsAt), style: pixelText(18, C.orange)),
                ]),
            ]),
          ),
          if (prof != null && !prof.emailVerified)
            GestureDetector(
              onTap: () => Navigator.push(context, PixelRoute((_) => SaveProgress(api: widget.api))),
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.all(14),
                color: C.white,
                child: Text('Ask a grown-up to save your progress to join the leaderboard',
                    style: pixelText(12, C.ink)),
              ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: b == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_msg ?? 'LOADING...',
                            textAlign: TextAlign.center, style: pixelText(13, Colors.white70, false)),
                        if (_msg != null) ...[
                          const SizedBox(height: 16),
                          PixelButton('RETRY', key: const Key('retry'), size: 13, onTap: _load),
                        ],
                      ]),
                    ),
                  )
                : b.rows.isEmpty
                    ? Center(
                        child: Text('No scores yet. Play a game!',
                            style: pixelText(13, Colors.white70, false)))
                    : ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                        for (final r in b.rows) _Row(r, me: r.rank == b.myRank),
                      ]),
          ),
          if (pinned)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _Row(BoardRow(b.myRank!, prof?.name ?? 'You', Store.face.value, b.myPoints), me: true),
            ),
        ]),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final BoardRow r;
  final bool me;
  const _Row(this.r, {this.me = false});
  @override
  Widget build(BuildContext context) => Container(
        key: me ? const ValueKey('me') : null,
        margin: const EdgeInsets.only(bottom: 6),
        color: me ? C.blue : C.ink2,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
            SizedBox(width: 36, child: Text('${r.rank}', style: pixelText(14, me ? C.white : C.orange))),
            SizedBox(
              width: 22,
              child: r.rank <= 3
                  ? PixelArt(crownArt, key: const ValueKey('crown'), size: 18, build: false)
                  : null,
            ),
            const SizedBox(width: 6),
            PixelArt(faceAt(r.face, me ? C.white : C.orange), size: 26, build: false),
            const SizedBox(width: 12),
            Expanded(
                child: Text(r.name,
                    style: pixelText(13), maxLines: 1, overflow: TextOverflow.ellipsis)),
            Text('${r.points}', style: pixelText(14, me ? C.white : C.orange)),
          ]),
      );
}
