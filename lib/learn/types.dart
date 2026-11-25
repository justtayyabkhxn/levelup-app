// Subjects and the 8 game types: name, icon, how-to-play rules and the engine.
import '../kit.dart';
import '../pixel.dart';
import 'dash.dart';
import 'match.dart';
import 'order.dart';
import 'pick.dart';
import 'pop.dart';
import 'rounds.dart';
import 'sort.dart';
import 'spell.dart';
import 'sprint.dart';

/// Plus/minus signs with a check that turns into a cross.
final mathsIcon = Sprite.art([
  [
    '................', '..oo............', '..oo.....oooooo.', 'oooooo..........',
    'oooooo..........', '..oo.....oooooo.', '..oo............', '................',
    '............bb..', '...........bb...', '....bb....bb....', '.....bb..bb.....',
    '......bbbb......', '.......bb.......', '................', '................',
  ],
  [
    '................', '..oo............', '..oo.....oooooo.', 'oooooo..........',
    'oooooo..........', '..oo.....oooooo.', '..oo............', '................',
    '................', '.....ww..ww.....', '......wwww......', '.......ww.......',
    '......wwww......', '.....ww..ww.....', '................', '................',
  ],
]);

/// Open book.
final englishIcon = Sprite.rows([
  '................', '..oooooo..oooooo', '.o....oo.o....o.', '.o.ww.oo.o.bb.o.',
  '.o....oo.o....o.', '.o.ww.oo.o.bb.o.', '.o....oo.o....o.', '.o.ww.oo.o....o.',
  '.o....oo.o.ww.o.', '.o....oo.o....o.', '..oooooo..oooooo', '................',
  '................', '................', '................', '................',
]);

/// Flask.
final scienceIcon = Sprite.rows([
  '................', '......oooo......', '.......oo.......', '.......oo.......',
  '.......oo.......', '......o..o......', '......o..o......', '.....o....o.....',
  '....o......o....', '...obbbbbbbbo...', '..obbbwwwbbbbo..', '..obbbbwbbbbbo..',
  '..obbbbwbbbbbo..', '...oooooooooo...', '................', '................',
]);

/// Globe.
final gkIcon = Sprite.rows([
  '................', '....oooooooo....', '..oo...oo...oo..', '.o..bb..oo...bo.',
  '.o.bbbb.oo..bbo.', 'o..bbbbb.o.bbb.o', 'oooooooooooooooo', 'o...bbbb.o..bb.o',
  '.o...bbb.o....o.', '.o....b..oo...o.', '..oo...oo...oo..', '....oooooooo....',
  '................', '................', '................', '................',
]);

const subjects = [('maths', 'MATHS'), ('english', 'ENGLISH'), ('science', 'SCIENCE'), ('gk', 'GK')];
final subjectIcons = {'maths': mathsIcon, 'english': englishIcon, 'science': scienceIcon, 'gk': gkIcon};

class TypeInfo {
  final String id, name, hint;
  final Sprite icon;
  final List<(String, String)> rules;
  final GameWidget Function(GameCtl ctl, List<Round> rounds) build;
  const TypeInfo(this.id, this.name, this.hint, this.icon, this.rules, this.build);
}

/// A blue check, then an orange cross.
final _sprintIcon = Sprite.art([
  [
    '................', '................', '................', '.............bb.',
    '............bbb.', '...........bbb..', '..bb......bbb...', '..bbb....bbb....',
    '...bbb..bbb.....', '....bbbbbb......', '.....bbbb.......', '......bb........',
    '................', '................', '................', '................',
  ],
  [
    '................', '................', '................', '..oo.......oo...',
    '..ooo.....ooo...', '...ooo...ooo....', '....ooo.ooo.....', '.....ooooo......',
    '......ooo.......', '.....ooooo......', '....ooo.ooo.....', '...ooo...ooo....',
    '..ooo.....ooo...', '..oo.......oo...', '................', '................',
  ],
]);

/// Four answer tiles, one picked.
final _quizIcon = Sprite.rows([
  '................', '.oooooo..bbbbbb.', '.o....o..bbbbwb.', '.o....o..bwbwbb.',
  '.o....o..bbwbbb.', '.oooooo..bbbbbb.', '................', '................',
  '.oooooo..oooooo.', '.o....o..o....o.', '.o....o..o....o.', '.o....o..o....o.',
  '.oooooo..oooooo.', '................', '................', '................',
]);

/// Rising bubbles.
final _popIcon = Sprite.rows([
  '................', '.....oooo.......', '....o....o......', '...o..w...o.....',
  '...o.w....o.....', '...o......o..bb.', '....o....o..b..b', '.....oooo...b.wb',
  '.............bb.', '..bbb...........', '.b.w.b....ooo...', '.b...b...o.w.o..',
  '..bbb....o...o..', '..........ooo...', '................', '................',
]);

/// Two columns joined by links.
final _matchIcon = Sprite.rows([
  '................', 'oooo........bbbb', 'oooowwwwwwwwbbbb', 'oooo........bbbb',
  '................', 'oooo........bbbb', 'oooowwwwwwwwbbbb', 'oooo........bbbb',
  '................', 'oooo........bbbb', 'oooowwwwwwwwbbbb', 'oooo........bbbb',
  '................', '................', '................', '................',
]);

/// A card dropping between two bins.
final _sortIcon = Sprite.rows([
  '................', '......wwww......', '......wwww......', '......wwww......',
  '.......ww.......', '................', '................', 'o....o....b....b',
  'o....o....b....b', 'o....o....b....b', 'oooooo....bbbbbb', '................',
  '................', '................', '................', '................',
]);

/// Steps, smallest to biggest.
final _orderIcon = Sprite.rows([
  '................', '............bbb.', '............bbb.', '........ooo.bbb.',
  '........ooo.bbb.', '....ooo.ooo.bbb.', '....ooo.ooo.bbb.', 'ooo.ooo.ooo.bbb.',
  'ooo.ooo.ooo.bbb.', '................', '................', '................',
  '................', '................', '................', '................',
]);

/// Three lanes: blue gates ahead, the orange runner, lane dashes that scroll.
final _dashIcon = Sprite.art([
  [
    '................', '.bbb..bbb..bbb..', '.b.b..bbb..b.b..', '.bbb..bbb..bbb..', '................',
    '.....w....w.....', '................', '.....w....w.....', '................', '.....w....w.....',
    '......ooo.......', '......owo.......', '......ooo.......', '.....o...o......', '................', '................',
  ],
  [
    '................', '.bbb..bbb..bbb..', '.b.b..bbb..b.b..', '.bbb..bbb..bbb..', '................',
    '................', '.....w....w.....', '................', '.....w....w.....', '................',
    '......ooo.......', '......owo.......', '......ooo.......', '......o.o.......', '................', '................',
  ],
]);

/// Letter tiles.
final _spellIcon = Sprite.rows([
  '................', '................', '................', '................',
  'ooooooo..bbbbbbb', 'ooowooo..bbwwbbb', 'oowowoo..bbwbwbb', 'oowwwoo..bbwwbbb',
  'oowowoo..bbwbwbb', 'oowowoo..bbwwbbb', 'ooooooo..bbbbbbb', '................',
  '................', '................', '................', '................',
]);

final types = <TypeInfo>[
  TypeInfo('sprint', 'Sprint', 'Right or wrong? Be quick!', _sprintIcon, const [
    ('TAP', 'RIGHT if it is correct, WRONG if it is not.'),
    ('GOAL', 'Answer before the bar runs out. It gets faster.'),
    ('BONUS', 'Every 3 right in a row earns an extra point, up to +2.'),
    ('AVOID', 'One wrong answer or a timeout ends the run.'),
  ], (c, r) => SprintGame(c, List<SprintRound>.from(r))),
  TypeInfo('quiz', 'Quiz', 'Pick the right answer.', _quizIcon, const [
    ('TAP', 'Pick the right answer from four.'),
    ('GOAL', 'Answer 20 questions before the clock runs out.'),
    ('BONUS', 'Every 3 right in a row earns an extra point, up to +2.'),
    ('AVOID', 'Three wrong answers and the run is over.'),
  ], (c, r) => PickGame(c, List<QuizRound>.from(r))),
  TypeInfo('pop', 'Pop', 'Pop the right bubble.', _popIcon, const [
    ('TAP', 'Pop the bubble with the right answer.'),
    ('GOAL', 'Catch it before it floats off the top.'),
    ('BONUS', 'Every 3 right in a row earns an extra point, up to +2.'),
    ('AVOID', 'A wrong pop or a missed answer costs a heart.'),
  ], (c, r) => PopGame(c, List<PopRound>.from(r))),
  TypeInfo('dash', 'Dash', 'Run through the right gate!', _dashIcon, const [
    ('MOVE', 'Swipe or tap a lane to switch lanes.'),
    ('GOAL', 'Be in the lane with the right answer when the gates reach you. They get faster.'),
    ('BONUS', 'Every 3 right in a row earns an extra point, up to +2.'),
    ('AVOID', 'Running through a wrong gate costs a heart. Three and the run is over.'),
  ], (c, r) => DashGame(c, List<QuizRound>.from(r))),
  TypeInfo('match', 'Match', 'Pair each question with its answer.', _matchIcon, const [
    ('TAP', 'Tap a left tile, then its answer on the right.'),
    ('GOAL', 'Match all 4 pairs to clear the round.'),
    ('BONUS', 'A round with no misses earns 2 extra points.'),
    ('AVOID', 'Three wrong pairs and the run is over.'),
  ], (c, r) => MatchGame(c, List<MatchRound>.from(r))),
  TypeInfo('sort', 'Sort', 'Send each card to its group.', _sortIcon, const [
    ('TAP', 'Tap or swipe a side to send the card there.'),
    ('GOAL', 'Sort every card before the time runs out.'),
    ('BONUS', 'A round sorted with no misses scores. 3 in a row earn extra, up to +2.'),
    ('AVOID', 'Three wrong sorts and the run is over.'),
  ], (c, r) => SortGame(c, List<SortRound>.from(r))),
  TypeInfo('order', 'Order', 'Put things in the right order.', _orderIcon, const [
    ('TAP', 'Tap tiles in order. Tap a placed tile to take it back.'),
    ('GOAL', 'Fill the slots in the right order. 20 seconds each, more if hard.'),
    ('BONUS', 'Every 3 right in a row earns an extra point, up to +2.'),
    ('AVOID', 'Three wrong orders and the run is over.'),
  ], (c, r) => OrderGame(c, List<OrderRound>.from(r))),
  TypeInfo('spell', 'Spell', 'Build the word from the clue.', _spellIcon, const [
    ('TAP', 'Tap letters to fill the blanks. Tap a filled blank to take it back.'),
    ('GOAL', 'Spell the word from the clue. 20 seconds each, more if hard.'),
    ('BONUS', 'Every 3 right in a row earns an extra point, up to +2.'),
    ('AVOID', 'Three wrong words and the run is over.'),
  ], (c, r) => SpellGame(c, List<SpellRound>.from(r))),
];

/// The shell's game for [subject] × [t]: run id `subject:type`, the subject's
/// music, and a fresh shuffle of [rounds] for every AGAIN.
GameInfo gameFor(String subject, TypeInfo t, List<Round> rounds) => GameInfo(
    '$subject:${t.id}', t.name, t.hint, t.icon, (c) => t.build(c, [...rounds]..shuffle()),
    subject: subject, rules: t.rules);
