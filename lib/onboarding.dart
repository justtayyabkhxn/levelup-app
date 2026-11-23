// First-run flow: Pixi greets, asks name and class, optionally a grown-up's
// email, then creates the student on the server. Each step is a PixelRoute.
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'pixel.dart';
import 'save_progress.dart';
import 'sound.dart';

/// Same rule as the server: trimmed, 1-20 code points.
bool validName(String s) {
  final n = s.trim().runes.length;
  return n >= 1 && n <= 20;
}

final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
bool validEmail(String s) => _emailRe.hasMatch(s.trim());

const _greeting = "Hi there! I'm Pixi.\nLet's play games and get super smart together!";

class Onboarding extends StatefulWidget {
  final VoidCallback onDone;
  final Api? api;
  const Onboarding({super.key, required this.onDone, this.api});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  String _name = '';
  int _grade = 0;
  String? _email;
  bool _consent = false;
  String _typed = '';
  Timer? _type;

  Api get _api => widget.api ?? Api.i;

  @override
  void initState() {
    super.initState();
    _type = Timer.periodic(const Duration(milliseconds: 40), (t) {
      final n = _typed.length + 1;
      if (n > _greeting.length) return t.cancel();
      setState(() => _typed = _greeting.substring(0, n));
      if (_greeting[n - 1].trim().isNotEmpty) Sfx.play('tick', vol: .5);
    });
  }

  @override
  void dispose() {
    _type?.cancel();
    super.dispose();
  }

  void _go(Widget page) => Navigator.push(context, PixelRoute((_) => page));

  Future<Profile> _create() => _api.createStudent(_name.trim(), _grade,
      email: _email, consent: _email != null && _consent);

  void _finish() {
    Navigator.popUntil(context, (r) => r.isFirst);
    widget.onDone();
  }

  void _toCreate() => _go(_CreateStep(create: _create, name: _name.trim(), onDone: _finish));

  void _toEmail() => _go(_EmailStep(
        onSkip: () {
          _email = null;
          _consent = false;
          _toCreate();
        },
        onSave: (e) {
          _email = e.trim();
          _consent = true;
          _toCreate();
        },
      ));

  void _toClass() => _go(_ClassStep(
        initial: _grade,
        onNext: (g) {
          _grade = g;
          _toEmail();
        },
      ));

  void _toName() => _go(_NameStep(
        initial: _name,
        onNext: (n) {
          _name = n;
          _toClass();
        },
      ));

  @override
  Widget build(BuildContext context) => _Page(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          PixelArt(face('up', 'grin'), size: 120),
          const SizedBox(height: 28),
          // Reserve the full height so the text never jumps while typing.
          Stack(children: [
            Opacity(opacity: 0, child: Text(_greeting, style: pixelText(14), textAlign: TextAlign.center)),
            Text(_typed, style: pixelText(14), textAlign: TextAlign.center),
          ]),
          const SizedBox(height: 32),
          PixelButton("LET'S GO", onTap: _toName),
          const SizedBox(height: 20),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _go(SaveProgress(login: true, api: widget.api, onDone: _finish)),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text('Already playing on another device? Log in',
                  style: pixelText(12, Colors.white70, false).copyWith(decoration: TextDecoration.underline),
                  textAlign: TextAlign.center),
            ),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- steps

class _Page extends StatelessWidget {
  final Widget child;
  final bool back;
  const _Page({required this.child, this.back = false});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            SizedBox(
              height: 52,
              child: back
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.pop(context),
                        icon: PixelArt(arrowArt, size: 22, build: false),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (_, bc) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: bc.maxHeight),
                    child: Center(child: child),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

Widget _ask(String q, [double pixi = 56]) => Column(children: [
      PixelArt(face('dot', 'smile'), size: pixi),
      const SizedBox(height: 16),
      Text(q, style: pixelText(20), textAlign: TextAlign.center),
      const SizedBox(height: 24),
    ]);

InputDecoration _deco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: pixelText(14, Colors.white38, false),
      filled: true,
      fillColor: C.ink2,
      counterText: '',
      border: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.line)),
      enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.line)),
      focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.orange, width: 2)),
    );

class _NameStep extends StatefulWidget {
  final String initial;
  final void Function(String) onNext;
  const _NameStep({required this.initial, required this.onNext});
  @override
  State<_NameStep> createState() => _NameStepState();
}

class _NameStepState extends State<_NameStep> {
  late final _c = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = validName(_c.text);
    final tooLong = _c.text.trim().runes.length > 20;
    return _Page(
      back: true,
      child: Column(children: [
        _ask('What should I call you?'),
        TextField(
          controller: _c,
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          style: pixelText(16),
          decoration: _deco('Your first name'),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => ok ? widget.onNext(_c.text.trim()) : null,
        ),
        if (tooLong) ...[
          const SizedBox(height: 8),
          Text('A shorter name, please (20 letters max).', style: pixelText(11, C.orange, false)),
        ],
        const SizedBox(height: 24),
        PixelButton('NEXT', onTap: ok ? () => widget.onNext(_c.text.trim()) : null),
      ]),
    );
  }
}

class _ClassStep extends StatefulWidget {
  final int initial;
  final void Function(int) onNext;
  const _ClassStep({required this.initial, required this.onNext});
  @override
  State<_ClassStep> createState() => _ClassStepState();
}

class _ClassStepState extends State<_ClassStep> {
  late int _g = widget.initial;
  @override
  Widget build(BuildContext context) => _Page(
        back: true,
        child: Column(children: [
          _ask('Which class are you in?'),
          GridView.count(
            crossAxisCount: 5,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var g = 1; g <= 10; g++)
                GestureDetector(
                  onTap: () {
                    Sfx.play('tick');
                    setState(() => _g = g);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    decoration: BoxDecoration(
                      color: g == _g ? C.blue : C.ink2,
                      border: Border.all(color: g == _g ? C.white : C.line, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: Text('$g', style: pixelText(22)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          PixelButton('NEXT', onTap: _g == 0 ? null : () => widget.onNext(_g)),
        ]),
      );
}

class _EmailStep extends StatefulWidget {
  final VoidCallback onSkip;
  final void Function(String) onSave;
  const _EmailStep({required this.onSkip, required this.onSave});
  @override
  State<_EmailStep> createState() => _EmailStepState();
}

class _EmailStepState extends State<_EmailStep> {
  final _c = TextEditingController();
  bool _consent = false;
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typed = _c.text.trim().isNotEmpty;
    final ok = validEmail(_c.text) && _consent;
    return _Page(
      back: true,
      child: Column(children: [
        _ask('Ask a grown-up to add their email so your progress is never lost.', 48),
        TextField(
          controller: _c,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          style: pixelText(14),
          decoration: _deco('grownup@email.com'),
          onChanged: (_) => setState(() {}),
        ),
        if (typed && !validEmail(_c.text)) ...[
          const SizedBox(height: 8),
          Text('That email looks a bit off.', style: pixelText(11, C.orange, false)),
        ],
        const SizedBox(height: 16),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _consent = !_consent),
          child: Semantics(
            checked: _consent,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                    color: _consent ? C.blue : C.ink2, border: Border.all(color: C.white, width: 2)),
                alignment: Alignment.center,
                child: _consent ? PixelArt(arrowArt.tint(C.white), size: 10, build: false) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    "I'm the parent/guardian and I agree to LevelUp saving my child's name, class and game progress.",
                    style: pixelText(11, Colors.white70, false)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 24),
        Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
          PixelButton('SAVE', onTap: ok ? () => widget.onSave(_c.text) : null),
          PixelButton('SKIP FOR NOW', color: C.ink2, onTap: widget.onSkip),
        ]),
      ]),
    );
  }
}

class _CreateStep extends StatefulWidget {
  final Future<Profile> Function() create;
  final String name;
  final VoidCallback onDone;
  const _CreateStep({required this.create, required this.name, required this.onDone});
  @override
  State<_CreateStep> createState() => _CreateStepState();
}

enum _S { busy, offline, failed, done }

class _CreateStepState extends State<_CreateStep> {
  _S _s = _S.busy;
  ApiError? _err;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    if (_s != _S.busy) setState(() => _s = _S.busy);
    try {
      await widget.create();
    } catch (e) {
      if (!mounted) return;
      final net = e is! ApiError || e.status == 0 || e.code == 'offline';
      setState(() {
        _s = net ? _S.offline : _S.failed;
        _err = e is ApiError ? e : null;
      });
      return;
    } finally {
      _running = false;
    }
    if (!mounted) return;
    setState(() => _s = _S.done);
    Sfx.play('good');
    await Future.delayed(const Duration(milliseconds: 1800));
    if (mounted) widget.onDone();
  }

  void _pop(int n) {
    for (var i = 0; i < n; i++) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bad = _s == _S.offline || _s == _S.failed;
    final emailTaken = _err?.code == 'email_in_use';
    final retryable = _s == _S.offline || (_err?.status ?? 0) >= 500;
    final text = switch (_s) {
      _S.busy => 'One moment...',
      _S.offline => 'Oops, no internet! Connect once to set up, then you can play offline.',
      _S.failed when emailTaken => 'This email already has a LevelUp account.',
      _S.failed => "Hmm, that didn't work. Let's check your answers.",
      _S.done => "Awesome, ${widget.name}! Let's level up!",
    };
    return PopScope(
      canPop: bad,
      child: _Page(
        back: bad,
        child: Column(children: [
          PixelArt(
              switch (_s) {
                _S.done => face('up', 'grin'),
                _S.busy => face('dot', 'smile'),
                _ => face('dot', 'frown'),
              },
              size: 96),
          const SizedBox(height: 24),
          Text(text, style: pixelText(_s == _S.done ? 20 : 14), textAlign: TextAlign.center),
          if (bad) ...[
            const SizedBox(height: 24),
            if (retryable) PixelButton('TRY AGAIN', onTap: _run),
            if (_s == _S.failed)
              PixelButton(emailTaken ? 'CHANGE EMAIL' : 'CHANGE MY ANSWERS',
                  color: C.ink2, onTap: () => _pop(emailTaken ? 1 : 3)),
          ],
        ]),
      ),
    );
  }
}
