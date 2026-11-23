import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'games.dart';
import 'api.dart';
import 'kit.dart';
import 'onboarding.dart';
import 'pixel.dart';
import 'save_progress.dart';
import 'sound.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  Api.i = Api();
  await Sfx.init();
  Sfx.music('home');
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: C.ink,
  ));
  runApp(const App());
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Store.signedIn,
        // The key resets the whole navigator, so a sign-out drops any open pages.
        builder: (_, signedIn, _) => MaterialApp(
          key: ValueKey(signedIn),
          title: 'LevelUp',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            scaffoldBackgroundColor: C.ink,
            fontFamily: font,
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            colorScheme: const ColorScheme.dark(primary: C.orange, secondary: C.blue, surface: C.ink),
          ),
          home: signedIn
              ? const Home()
              : Onboarding(onDone: () => Store.signedIn.value = true),
        ),
      );
}

void _buzz() {
  if (Store.haptics) HapticFeedback.selectionClick();
}

// ---------------------------------------------------------------- home

class Home extends StatefulWidget {
  final Api? api;
  const Home({super.key, this.api});
  @override
  State<Home> createState() => _HomeState();
}

const _subjects = [('maths', 'MATHS'), ('english', 'ENGLISH'), ('science', 'SCIENCE'), ('gk', 'GK')];

class _HomeState extends State<Home> with SingleTickerProviderStateMixin {
  late final _enter =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();

  Api get _api => widget.api ?? Api.i;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  /// Pulls the profile (coins, class, verified) and pushes queued runs; silent offline.
  Future<void> _sync() async {
    try {
      Store.setCoins((await _api.me()).coins);
      if (mounted) setState(() {});
      final queued = Store.peekQueue().isNotEmpty;
      await _api.flushQueue();
      if (queued) Store.setCoins((await _api.me()).coins);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  Future<void> _open(Widget page) async {
    _buzz();
    await Navigator.push(context, PixelRoute((_) => page));
    if (mounted) setState(() {}); // refresh bests / chest / profile
  }

  Future<void> _pickClass() async {
    _buzz();
    final g = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: C.ink,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('WHICH CLASS?', style: pixelText(18)),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var g = 1; g <= 10; g++)
                GestureDetector(
                  onTap: () => Navigator.pop(context, g),
                  child: Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    color: g == Store.profile?.grade ? C.blue : C.ink2,
                    child: Text('$g', style: pixelText(22)),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (g == null || g == Store.profile?.grade) return;
    try {
      await _api.update(grade: g);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not change class. Check your internet.')));
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final prof = Store.profile;
    var n = 0; // tile index across sections, for the entrance stagger
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Row(children: [
                Expanded(
                  child: Text(prof == null ? 'Hi!' : 'Hi, ${prof.name}!',
                      style: pixelText(22), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                if (prof != null) ...[
                  GestureDetector(
                    onTap: _pickClass,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      color: C.blue,
                      child: Text('CLASS ${prof.grade}', style: pixelText(12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                const CoinChip(),
              ]),
            ),
          ),
          if (prof != null && !prof.emailVerified)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverToBoxAdapter(
                child: GestureDetector(
                  onTap: () => _open(SaveProgress(api: widget.api)),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    color: C.white,
                    child: Text('Save your progress ✦', style: pixelText(14, C.ink)),
                  ),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            sliver: SliverToBoxAdapter(
              child: _Hero(
                onFaces: () => _open(FacesPage(api: _api)),
                onChest: () async {
                  _buzz();
                  await showGeneralDialog(
                    context: context,
                    barrierDismissible: true,
                    barrierLabel: 'chest',
                    barrierColor: C.ink.withValues(alpha: .85),
                    transitionDuration: const Duration(milliseconds: 300),
                    transitionBuilder: (_, a, _, child) => Transform.scale(
                        scale: Curves.easeOutBack.transform(a.value), child: child),
                    pageBuilder: (_, _, _) => ChestDialog(api: _api),
                  );
                  if (mounted) setState(() {});
                },
              ),
            ),
          ),
          for (final (id, label) in _subjects) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              sliver: SliverToBoxAdapter(child: Text(label, style: pixelText(16, C.orange))),
            ),
            Builder(builder: (_) {
              final list = games.where((g) => g.subject == id).toList();
              final start = n;
              n += list.length;
              return SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  itemCount: list.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .86),
                  itemBuilder: (_, i) {
                    final a = CurvedAnimation(
                        parent: _enter,
                        curve: Interval(min((start + i) * .04, .6), min((start + i) * .04 + .4, 1),
                            curve: Curves.easeOutBack));
                    return AnimatedBuilder(
                      animation: a,
                      builder: (_, child) => Opacity(
                        opacity: a.value.clamp(0, 1),
                        child: Transform.translate(offset: Offset(0, (1 - a.value) * 40), child: child),
                      ),
                      child: GameTile(list[i], light: (i + start) % 2 == 0,
                          onTap: () => _open(GameShell(list[i]))),
                    );
                  },
                ),
              );
            }),
          ],
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Wrap(spacing: 20, children: [
                  _Toggle('SOUND', Store.sound, () => setState(() {
                        Store.sound = !Store.sound;
                        Sfx.play('click');
                      })),
                  _Toggle('MUSIC', Store.music, () => setState(() {
                        Store.music = !Store.music;
                        Sfx.refreshMusic('home');
                      })),
                  _Toggle('HAPTICS', Store.haptics, () => setState(() {
                        Store.haptics = !Store.haptics;
                        _buzz();
                      })),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class CoinChip extends StatelessWidget {
  const CoinChip({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Store.coins,
        builder: (_, v, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: C.ink2,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            PixelArt(coinArt, size: 18, fps: 6),
            const SizedBox(width: 8),
            TweenAnimationBuilder<double>(
              tween: Tween(end: v.toDouble()),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, x, _) => Text('${x.round()}', style: pixelText(16, C.orange)),
            ),
          ]),
        ),
      );
}

/// The player's face, alive: blinks, gets poked, says things.
class _Hero extends StatefulWidget {
  final VoidCallback onFaces, onChest;
  const _Hero({required this.onFaces, required this.onChest});
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  static const _lines = ['READY?', 'ONE MORE GO', 'PICK A GAME', 'BEAT YOUR BEST', 'HI!'];
  Timer? _tick;
  int _t = 0;
  Sprite? _poke;
  bool _soft = true;
  String _line = 'HI!';

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 380), (_) {
      if (!mounted) return;
      setState(() {
        _t++;
        _soft = true;
      });
    });
    Store.face.addListener(_changed);
  }

  void _changed() => setState(() => _soft = false);

  @override
  void dispose() {
    _tick?.cancel();
    Store.face.removeListener(_changed);
    super.dispose();
  }

  void _pokeIt() {
    Sfx.play('good', pitch: .9 + Random().nextDouble() * .3, vol: .6);
    _buzz();
    setState(() {
      _soft = false;
      _poke = face('shut', 'o');
      _line = _lines[Random().nextInt(_lines.length)];
    });
    Future.delayed(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      setState(() {
        _soft = false;
        _poke = face(['up', 'wide', 'shut'][Random().nextInt(3)], ['grin', 'smile', 'open'][Random().nextInt(3)]);
      });
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _poke = null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = Store.face.value;
    final blink = _t % 9 == 0;
    final base = blink ? face('shut', mouths[i % 6]) : faceAt(i);
    final chest = Store.canClaim;
    return Container(
      color: C.orange,
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        GestureDetector(
          onTapDown: (_) => _pokeIt(),
          child: Container(
            color: C.ink,
            padding: const EdgeInsets.all(14),
            child: PixelArt(_poke ?? base, size: 58, morph: !_soft),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(_line, key: ValueKey(_line), style: pixelText(18)),
            ),
            const SizedBox(height: 4),
            Text('STREAK ${Store.streak} DAY${Store.streak == 1 ? '' : 'S'}',
                style: pixelText(11, C.ink, false)),
            const SizedBox(height: 12),
            Wrap(spacing: 4, runSpacing: 4, children: [
              PixelButton('FACES', onTap: widget.onFaces, color: C.ink, size: 11),
              _Pulse(
                on: chest,
                child: PixelButton(chest ? 'CHEST!' : 'CHEST',
                    onTap: widget.onChest, color: chest ? C.blue : C.ink, size: 11),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Pulse extends StatefulWidget {
  final bool on;
  final Widget child;
  const _Pulse({required this.on, required this.child});
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Pulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final calm = MediaQuery.of(context).disableAnimations;
    if (widget.on && !calm) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c,
      builder: (_, c) => Transform.scale(scale: 1 + _c.value * .08, child: c),
      child: widget.child);
}

class GameTile extends StatefulWidget {
  final GameInfo info;
  final bool light;
  final VoidCallback onTap;
  const GameTile(this.info, {super.key, required this.light, required this.onTap});
  @override
  State<GameTile> createState() => _GameTileState();
}

class _GameTileState extends State<GameTile> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final light = widget.light;
    final best = Store.best(widget.info.id);
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? .94 : 1,
        duration: const Duration(milliseconds: 90),
        child: Container(
          color: light ? C.white : C.orange,
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Center(
                child: AnimatedSlide(
                  offset: Offset(0, _down ? .06 : 0),
                  duration: const Duration(milliseconds: 90),
                  child: LayoutBuilder(
                    builder: (_, bc) => PixelArt(widget.info.icon,
                        size: min(bc.maxWidth, bc.maxHeight) * .58, invert: !light, fps: 3),
                  ),
                ),
              ),
            ),
            Text(widget.info.name.toUpperCase(), style: pixelText(15, C.ink)),
            const SizedBox(height: 2),
            Text(best > 0 ? 'BEST $best' : 'NEW', style: pixelText(10, light ? C.orange : C.white, false)),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- faces

final _mystery = Sprite.rows([
  'ooooooooo', 'o..ooo..o', 'o.....o.o', 'o....o..o', 'o...o...o',
  'o.......o', 'o...o...o', 'o.......o', 'ooooooooo',
]);
const facePrice = 50;

class FacesPage extends StatefulWidget {
  final Api? api;
  const FacesPage({super.key, this.api});
  @override
  State<FacesPage> createState() => _FacesPageState();
}

class _FacesPageState extends State<FacesPage> {
  Sprite _reveal = _mystery;
  int _burstKey = 0;
  bool _rolling = false;
  String? _msg;
  Api get _api => widget.api ?? Api.i;

  Future<void> _roll() async {
    final locked = [for (var i = 0; i < 36; i++) if (!Store.unlocked.contains(i)) i];
    if (_rolling || locked.isEmpty || Store.coins.value < facePrice) return;
    _rolling = true;
    final pick = locked[Random().nextInt(locked.length)];
    try {
      await _api.buyFace(pick); // server takes the coins and records the face
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _rolling = false;
        _msg = e is ApiError && e.status >= 400 && e.status < 500 && e.status != 408
            ? "Couldn't get a face. Try again."
            : 'Connect to the internet to get a face';
      });
      return;
    }
    if (mounted) setState(() => _msg = null);
    // shuffle through moods, slowing down, then land
    for (var k = 0; k < 9; k++) {
      await Future.delayed(Duration(milliseconds: 60 + k * 25));
      if (!mounted) return;
      _buzz();
      Sfx.play('tick', pitch: 1 + k * .06);
      setState(() => _reveal = faceAt(Random().nextInt(36), C.white));
    }
    await Future.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    Store.pickFace(pick);
    _api.update(face: pick).then((_) {}, onError: (_) {});
    Sfx.play('unlock');
    if (Store.haptics) HapticFeedback.mediumImpact();
    setState(() {
      _reveal = faceAt(pick);
      _burstKey++;
      _rolling = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final owned = Store.unlocked;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
            child: Row(children: [
              IconButton(
                  onPressed: () => Navigator.pop(context), icon: PixelArt(arrowArt, size: 22, build: false)),
              Text('FACES', style: pixelText(20)),
              const SizedBox(width: 8),
              Text('${owned.length}/36', style: pixelText(12, C.orange, false)),
              const Spacer(),
              const CoinChip(),
            ]),
          ),
          // the machine
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            color: C.orange,
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Stack(alignment: Alignment.center, children: [
                Container(
                    color: C.ink,
                    padding: const EdgeInsets.all(12),
                    child: PixelArt(_reveal, size: 58, morph: !_rolling)),
                if (_burstKey > 0) PixelBurst(key: ValueKey(_burstKey)),
              ]),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('NEW FACE', style: pixelText(16)),
                  const SizedBox(height: 4),
                  Text('Faces play every game with you', style: pixelText(10, C.ink, false)),
                  const SizedBox(height: 12),
                  if (_msg != null) ...[
                    Text(_msg!, style: pixelText(10, C.white, false)),
                    const SizedBox(height: 8),
                  ],
                  ValueListenableBuilder<int>(
                    valueListenable: Store.coins,
                    builder: (_, c, _) => PixelButton(
                      owned.length >= 36 ? 'ALL FOUND' : 'OPEN $facePrice',
                      icon: PixelArt(coinArt, size: 14, build: false, invert: true),
                      color: C.ink,
                      size: 12,
                      onTap: c >= facePrice && owned.length < 36 && !_rolling ? _roll : null,
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable: Store.face,
              builder: (_, sel, _) => GridView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: 36,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6, mainAxisSpacing: 8, crossAxisSpacing: 8),
                itemBuilder: (_, i) {
                  final has = owned.contains(i);
                  return GestureDetector(
                    onTap: has
                        ? () {
                            _buzz();
                            Store.pickFace(i);
                            _api.update(face: i).then((_) {}, onError: (_) {});
                          }
                        : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      decoration: BoxDecoration(
                        color: i == sel ? C.blue : C.ink2,
                        border: Border.all(color: i == sel ? C.white : Colors.transparent, width: 2),
                      ),
                      padding: const EdgeInsets.all(6),
                      alignment: Alignment.center,
                      child: PixelArt(has ? faceAt(i, i == sel ? C.white : C.orange) : _mystery.tint(C.line),
                          size: 26),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// One-shot burst of square pixels from the centre.
class PixelBurst extends StatefulWidget {
  final int count;
  const PixelBurst({super.key, this.count = 28});
  @override
  State<PixelBurst> createState() => _PixelBurstState();
}

class _PixelBurstState extends State<PixelBurst> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..forward();
  late final _parts = List.generate(widget.count, (i) {
    final r = Random();
    final a = r.nextDouble() * pi * 2;
    return (Offset(cos(a), sin(a)) * (60 + r.nextDouble() * 80), [C.white, C.blue, C.orange][i % 3],
        4.0 + r.nextInt(4) * 2);
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(size: const Size(1, 1), painter: _BurstPainter(_c, _parts)),
      );
}

class _BurstPainter extends CustomPainter {
  final Animation<double> t;
  final List<(Offset, Color, double)> parts;
  _BurstPainter(this.t, this.parts) : super(repaint: t);
  static final _p = Paint()..isAntiAlias = false;
  @override
  void paint(Canvas c, Size s) {
    final k = Curves.easeOutCubic.transform(t.value);
    for (final (v, col, sz) in parts) {
      _p.color = col.withValues(alpha: 1 - t.value);
      final o = s.center(Offset.zero) + v * k + Offset(0, 60 * t.value * t.value);
      c.drawRect(Rect.fromCenter(center: o, width: sz, height: sz), _p);
    }
  }

  @override
  bool shouldRepaint(_BurstPainter o) => false;
}

// ---------------------------------------------------------------- chest

class ChestDialog extends StatefulWidget {
  final Api? api;
  const ChestDialog({super.key, this.api});
  @override
  State<ChestDialog> createState() => _ChestDialogState();
}

class _ChestDialogState extends State<ChestDialog> {
  static final _closed = Sprite(16, 16, [chestArt.frames[0]]);
  static final _open = Sprite(16, 16, [chestArt.frames[1]]);
  int? _won;
  String? _msg;
  bool _busy = false;
  Api get _api => widget.api ?? Api.i;

  Future<void> _claim() async {
    if (_won != null || _busy || !Store.canClaim) return;
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final r = await _api.claimChest();
      if (!mounted) return;
      if (Store.haptics) HapticFeedback.mediumImpact();
      Sfx.play('chest');
      Sfx.play('chest');
      setState(() {
        _busy = false;
        _won = r.won;
      });
    } catch (e) {
      final claimed = e is ApiError && e.code == 'already_claimed';
      if (claimed) {
        try {
          await _api.me(); // pick up today's claim made elsewhere
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _msg = claimed
            ? null
            : e is ApiError && e.status >= 400 && e.status < 500 && e.status != 408
                ? "Couldn't open the chest. Try again."
                : 'Connect to the internet to open the chest';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final can = Store.canClaim;
    final days = Store.streak;
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: 300,
          decoration: const BoxDecoration(
              color: C.white, boxShadow: [BoxShadow(color: C.orange, offset: Offset(8, 8))]),
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_won != null ? 'NICE!' : 'DAILY CHEST', style: pixelText(20, C.ink)),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: _claim,
              child: Stack(alignment: Alignment.center, children: [
                PixelArt(_won != null ? _open : _closed, size: 88),
                if (_won != null) const PixelBurst(count: 36),
              ]),
            ),
            const SizedBox(height: 12),
            if (_won != null)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: _won!.toDouble()),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text('+${v.round()}', style: pixelText(36, C.orange)),
              )
            else
              Text(_msg ?? (can ? 'TAP TO OPEN' : 'COME BACK TOMORROW'),
                  style: pixelText(13, C.ink, false), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            // 7-day streak pips
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var d = 0; d < 7; d++)
                Container(
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.all(3),
                  color: d < days % 7 || (days > 0 && days % 7 == 0) ? C.blue : C.ink2,
                  alignment: Alignment.center,
                  child: Text('${d + 1}', style: pixelText(10)),
                ),
            ]),
            const SizedBox(height: 8),
            Text('KEEP THE STREAK FOR BIGGER CHESTS', style: pixelText(9, C.ink, false), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            PixelButton(_won != null || !can ? 'CLOSE' : 'OPEN',
                size: 13, onTap: _won != null || !can ? () => Navigator.pop(context) : _claim),
          ]),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Toggle(this.label, this.on, this.onTap);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 10,
              height: 10,
              color: on ? C.orange : C.line,
            ),
            const SizedBox(width: 6),
            Text(label, style: pixelText(11, on ? Colors.white70 : Colors.white30, false)),
          ]),
        ),
      );
}
