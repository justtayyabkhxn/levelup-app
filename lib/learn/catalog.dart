// The five learning games: ids and names match the server's GAMES table.
import '../kit.dart';
import '../pixel.dart';
import 'pick.dart';
import 'spell.dart';
import 'sprint.dart';
import 'ui.dart';

final sumsIcon = Sprite.art([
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

/// Book with a blank to fill.
final fillIcon = Sprite.rows([
  '................', '..oooooo..oooooo', '.o....oo.o....o.', '.o.ww.oo.o.bb.o.',
  '.o....oo.o....o.', '.o.ww.oo.o.bb.o.', '.o....oo.o....o.', '.o.ww.oo.o....o.',
  '.o....oo.o.ww.o.', '.o....oo.o....o.', '..oooooo..oooooo', '................',
  '................', '................', '................', '................',
]);

/// Flask with a T inside.
final tfIcon = Sprite.rows([
  '................', '......oooo......', '.......oo.......', '.......oo.......',
  '.......oo.......', '......o..o......', '......o..o......', '.....o....o.....',
  '....o......o....', '...obbbbbbbbo...', '..obbbwwwbbbbo..', '..obbbbwbbbbbo..',
  '..obbbbwbbbbbo..', '...oooooooooo...', '................', '................',
]);

final gkIcon = Sprite.rows([
  '................', '....oooooooo....', '..oo...oo...oo..', '.o..bb..oo...bo.',
  '.o.bbbb.oo..bbo.', 'o..bbbbb.o.bbb.o', 'oooooooooooooooo', 'o...bbbb.o..bb.o',
  '.o...bbb.o....o.', '.o....b..oo...o.', '..oo...oo...oo..', '....oooooooo....',
  '................', '................', '................', '................',
]);

final spellIcon = Sprite.rows([
  '................', '................', '................', '................',
  'ooooooo..bbbbbbb', 'ooowooo..bbwwbbb', 'oowowoo..bbwbwbb', 'oowwwoo..bbwwbbb',
  'oowowoo..bbwbwbb', 'oowowoo..bbwwbbb', 'ooooooo..bbbbbbb', '................',
  '................', '................', '................', '................',
]);

final games = <GameInfo>[
  GameInfo('sums', 'Sums', 'Is the sum right? Be quick!', sumsIcon,
      (c) => LearnGame(c, 'sums', SprintGame.new),
      learn: true,
      subject: 'maths',
      rules: [
        ('TAP', 'RIGHT if the sum is correct, WRONG if it is not.'),
        ('GOAL', 'Answer before the bar runs out. It gets faster.'),
        ('BONUS', 'Every 3 right in a row earns an extra point.'),
        ('AVOID', 'One wrong answer or a timeout ends the run.'),
      ]),
  GameInfo('fill-gap', 'Fill the Gap', 'Pick the word that fits.', fillIcon,
      (c) => LearnGame(c, 'fill-gap', PickGame.new),
      learn: true,
      subject: 'english',
      rules: [
        ('TAP', 'Pick the answer that fits the sentence.'),
        ('GOAL', 'Answer 20 questions before the clock runs out.'),
        ('BONUS', 'Every 3 right in a row earns an extra point.'),
        ('AVOID', 'Three wrong answers and the run is over.'),
      ]),
  GameInfo('true-false', 'True or False', 'Science facts: true or false?', tfIcon,
      (c) => LearnGame(c, 'true-false', SprintGame.new),
      learn: true,
      subject: 'science',
      rules: [
        ('TAP', 'RIGHT if the fact is true, WRONG if it is not.'),
        ('GOAL', 'Answer before the bar runs out. It gets faster.'),
        ('BONUS', 'Every 3 right in a row earns an extra point.'),
        ('AVOID', 'One wrong answer or a timeout ends the run.'),
      ]),
  GameInfo('gk-rush', 'GK Rush', 'General knowledge, fast.', gkIcon,
      (c) => LearnGame(c, 'gk-rush', PickGame.new),
      learn: true,
      subject: 'gk',
      rules: [
        ('TAP', 'Pick the right answer from four.'),
        ('GOAL', 'Answer 20 questions before the clock runs out.'),
        ('BONUS', 'Every 3 right in a row earns an extra point.'),
        ('AVOID', 'Three wrong answers and the run is over.'),
      ]),
  GameInfo('spell-it', 'Spell It', 'Build the word from the clue.', spellIcon,
      (c) => LearnGame(c, 'spell-it', SpellGame.new),
      learn: true,
      subject: 'english',
      rules: [
        ('TAP', 'Tap letters to fill the blanks. Tap a filled blank to take it back.'),
        ('GOAL', 'Spell the word from the clue. 20 seconds each.'),
        ('BONUS', 'Every 3 right in a row earns an extra point.'),
        ('AVOID', 'Three wrong words and the run is over.'),
      ]),
];
