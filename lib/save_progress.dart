// Save progress (email code) and log in on another device (same flow, purpose
// 'login'). Email + consent -> 6-digit code -> done.
import 'package:flutter/material.dart';

import 'api.dart';
import 'onboarding.dart' show validEmail;
import 'pixel.dart';
import 'sound.dart';
import 'store.dart';

enum _Step { email, code, done }

class SaveProgress extends StatefulWidget {
  final bool login;
  final Api? api;

  /// Called by DONE; defaults to popping the page.
  final VoidCallback? onDone;
  const SaveProgress({super.key, this.login = false, this.api, this.onDone});
  @override
  State<SaveProgress> createState() => _SaveProgressState();
}

class _SaveProgressState extends State<SaveProgress> {
  final _email = TextEditingController(), _code = TextEditingController();
  late String _purpose = widget.login ? 'login' : 'verify';
  _Step _step = _Step.email;
  bool _consent = false, _busy = false, _taken = false;
  String? _msg;

  Api get _api => widget.api ?? Api.i;
  bool get _isLogin => _purpose == 'login';

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  String _friendly(Object e) {
    if (e is ApiError) {
      switch (e.code) {
        case 'slow_down':
          return 'Too many tries. Wait a minute and try again.';
        case 'no_account':
          return 'No LevelUp account with this email. Check the spelling.';
        case 'bad_email':
          return 'That email looks a bit off.';
        case 'mail_unavailable':
          return "Saving progress isn't available yet — please try later.";
        case 'bad_code' || 'code_expired' || 'too_many_attempts':
          return "That code didn't work. Check it, or ask for a new one.";
        case 'unauthorized':
          return 'Please restart the app and try again.';
      }
      if (e.status >= 400 && e.status < 500 && e.status != 408) {
        return "Hmm, that didn't work. Try again.";
      }
    }
    return 'No internet. Connect and try again.';
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _msg = null;
      _taken = false;
    });
    try {
      await job();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _taken = e is ApiError && e.status == 409 && e.code == 'email_in_use';
        _msg = _taken ? 'This email already has a LevelUp account' : _friendly(e);
      });
      return;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() => _run(() async {
        await _api.sendCode(_email.text.trim(), _purpose);
        if (mounted) setState(() => _step = _Step.code);
      });

  Future<void> _verify() => _run(() async {
        final p = await _api.verify(_email.text.trim(), _code.text.trim(), _purpose);
        Store.setCoins(p.coins);
        Sfx.play('good');
        if (mounted) setState(() => _step = _Step.done);
      });

  void _logInInstead() {
    _purpose = 'login';
    _code.clear();
    _send();
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.email => _emailStep(),
      _Step.code => _codeStep(),
      _Step.done => _doneStep(),
    };
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 52,
            child: Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.pop(context),
                icon: PixelArt(arrowArt, size: 22, build: false),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Center(child: body),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _title(String s) => Column(children: [
        PixelArt(face('dot', 'smile'), size: 56),
        const SizedBox(height: 16),
        Text(s, style: pixelText(18), textAlign: TextAlign.center),
        const SizedBox(height: 24),
      ]);

  Widget _error() => _msg == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_msg!, style: pixelText(12, C.orange, false), textAlign: TextAlign.center),
        );

  Widget _emailStep() {
    final ok = validEmail(_email.text) && (_isLogin || _consent);
    return Column(children: [
      _title(_isLogin
          ? "Log in with your grown-up's email"
          : 'Ask a grown-up to add their email so your progress is never lost.'),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        style: pixelText(14),
        decoration: _field('grownup@email.com'),
        onChanged: (_) => setState(() {}),
      ),
      if (!_isLogin) ...[
        const SizedBox(height: 16),
        GestureDetector(
          key: const ValueKey('consent'),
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
      ],
      _error(),
      const SizedBox(height: 24),
      Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
        PixelButton('SEND CODE', onTap: ok && !_busy ? _send : null),
        // The server already answers 409 email_in_use at /auth/code.
        if (_taken) PixelButton('LOG IN INSTEAD', color: C.blue, onTap: _busy ? null : _logInInstead),
      ]),
    ]);
  }

  Widget _codeStep() => Column(children: [
        _title('We sent a 6-digit code to ${_email.text.trim()}'),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofocus: true,
          textAlign: TextAlign.center,
          style: pixelText(24),
          decoration: _field('000000'),
          onChanged: (_) => setState(() {}),
        ),
        _error(),
        const SizedBox(height: 24),
        Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
          PixelButton('VERIFY', onTap: _code.text.trim().length == 6 && !_busy ? _verify : null),
          if (_taken) PixelButton('LOG IN INSTEAD', color: C.blue, onTap: _busy ? null : _logInInstead),
          if (!_taken) PixelButton('NEW CODE', color: C.ink2, onTap: _busy ? null : _send),
        ]),
      ]);

  Widget _doneStep() => Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutBack,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: PixelArt(face('up', 'grin'), size: 110),
        ),
        const SizedBox(height: 24),
        Text(_isLogin ? 'Welcome back!' : 'Progress saved!', style: pixelText(22)),
        const SizedBox(height: 24),
        PixelButton('DONE', onTap: widget.onDone ?? () => Navigator.pop(context)),
      ]);
}

InputDecoration _field(String hint) => InputDecoration(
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
