import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
import 'sound.dart';
import 'store.dart';

/// Shown in Settings; keep in step with pubspec.yaml.
const appVersion = '1.0.0';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  void _apply(VoidCallback set) {
    setState(set);
    Sfx.applySettings();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Text('<', style: pixelText(20, C.orange))),
              ),
              Text('SETTINGS', style: pixelText(22)),
            ]),
            const SizedBox(height: 24),
            _Switch('SOUND', Store.soundOn, (v) => _apply(() => Store.soundOn = v)),
            const SizedBox(height: 20),
            _Steps('MUSIC', Store.musicVol, (v) => _apply(() => Store.musicVol = v)),
            const SizedBox(height: 20),
            _Steps('SOUNDS', Store.sfxVol, (v) {
              _apply(() => Store.sfxVol = v);
              Sfx.play('tick');
            }),
            const SizedBox(height: 20),
            _Switch('HAPTICS', Store.haptics, (v) {
              setState(() => Store.haptics = v);
              if (v) HapticFeedback.selectionClick();
            }),
            const SizedBox(height: 36),
            Text('About LevelUp by Find My Tutor', style: pixelText(11, Colors.white70, false)),
            const SizedBox(height: 6),
            Text('Version $appVersion', style: pixelText(10, Colors.white38, false)),
          ]),
        ),
      );
}

class _Switch extends StatelessWidget {
  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;
  const _Switch(this.label, this.on, this.onChanged);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => onChanged(!on),
        behavior: HitTestBehavior.opaque,
        child: Row(children: [
          Expanded(child: Text(label, style: pixelText(13))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: on ? C.orange : C.line,
            child: Text(on ? 'ON' : 'OFF', style: pixelText(12, on ? C.white : Colors.white54)),
          ),
        ]),
      );
}

/// 10-block pixel slider: tap or drag. Values are 0.0, 0.1 ... 1.0.
class _Steps extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  const _Steps(this.label, this.value, this.onChanged);

  @override
  Widget build(BuildContext context) {
    final on = (value * 10).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(label, style: pixelText(13))),
        Text('${on * 10}%', style: pixelText(11, Colors.white70, false)),
      ]),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (_, box) {
        void at(double dx) => onChanged((dx / box.maxWidth * 10).ceil().clamp(0, 10) / 10);
        return GestureDetector(
          key: Key('slider_$label'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => at(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
          child: SizedBox(
            height: 32,
            child: Row(children: [
              for (var i = 0; i < 10; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(right: 3),
                    color: i < on ? C.orange : C.line,
                  ),
                ),
            ]),
          ),
        );
      }),
    ]);
  }
}
