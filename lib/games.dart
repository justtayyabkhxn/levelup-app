import 'kit.dart';
import 'games/bricks.dart';
import 'games/climb.dart';
import 'games/echo.dart';
import 'games/flip.dart';
import 'games/hop.dart';
import 'games/lanes.dart';
import 'games/merge.dart';
import 'games/mood.dart';
import 'games/odd.dart';
import 'games/orbit.dart';
import 'games/pairs.dart';
import 'games/rain.dart';
import 'games/reflex.dart';
import 'games/slide.dart';
import 'games/stack.dart';
import 'games/sums.dart';
import 'games/sweep.dart';
import 'games/timing.dart';
import 'games/trail.dart';
import 'games/whack.dart';

final games = <GameInfo>[
  GameInfo('stack', 'Stack', 'Build the tallest tower you can.', stackIcon, StackGame.new, rules: [
    ('TAP', 'Drop the sliding block onto the tower.'),
    ('GOAL', 'Line it up with the block below. Overhang gets sliced off.'),
    ('BONUS', 'Perfect drops chain combos and grow the block back.'),
    ('AVOID', 'Missing the tower completely ends the run.'),
  ]),
  GameInfo('rain', 'Rain', 'Survive the falling ink storm.', rainIcon, RainGame.new, rules: [
    ('DRAG', 'Slide anywhere to move left and right.'),
    ('GOAL', 'Catch orange hearts. Every few seconds alive scores too.'),
    ('BONUS', 'Chain hearts for combos. Near misses score CLOSE.'),
    ('AVOID', 'White blocks. One hit ends the run.'),
  ]),
  GameInfo('merge', 'Merge', 'Climb the ladder of pictures.', mergeIcon, MergeGame.new, coinDiv: 20, rules: [
    ('SWIPE', 'Slide every tile up, down, left or right.'),
    ('GOAL', 'Two matching pictures merge into the next one.'),
    ('BONUS', 'Several merges in one swipe make a combo.'),
    ('AVOID', 'A full board with no moves left.'),
  ]),
  GameInfo('hop', 'Hop', 'Run as far as you can.', hopIcon, HopGame.new, rules: [
    ('TAP', 'Jump. Hold longer to jump higher.'),
    ('GOAL', 'Clear obstacles and grab coins in the air.'),
    ('BONUS', 'Clear an obstacle by a hair for CLOSE.'),
    ('AVOID', 'Blocks and spikes. The run speeds up.'),
  ]),
  GameInfo('mood', 'Mood', 'Read faces faster than anyone.', moodIcon, MoodGame.new, rules: [
    ('TAP', 'The face on the wall that matches the target.'),
    ('GOAL', 'Match eyes AND mouth. Later faces differ by one detail.'),
    ('BONUS', 'Quick answers build a combo.'),
    ('AVOID', 'Wrong taps cost time. The timer shrinks each round.'),
  ]),
  GameInfo('trail', 'Trail', 'Grow the longest trail.', trailIcon, TrailGame.new, rules: [
    ('SWIPE', 'Steer up, down, left or right.'),
    ('GOAL', 'Eat coins to grow. Blue stars are worth more.'),
    ('BONUS', 'Eat again within 2 seconds to chain.'),
    ('AVOID', 'The walls and your own tail.'),
  ]),
  GameInfo('whack', 'Bonk', 'Bonk the happy faces as they pop up.', whackIcon, WhackGame.new, rules: [
    ('TAP', 'Happy orange faces before they hide.'),
    ('BONUS', 'Blue golden faces are worth 5.'),
    ('AVOID', 'White grumpy faces, and letting happy ones escape.'),
    ('LIVES', 'Three strikes and you are out.'),
  ]),
  GameInfo('orbit', 'Orbit', 'Circle the core and stay alive.', orbitIcon, OrbitGame.new, rules: [
    ('TAP', 'Switch between the inner and outer ring.'),
    ('GOAL', 'Collect coins on the rings. Each lap scores.'),
    ('BONUS', 'Slip past hazards closely for CLOSE.'),
    ('AVOID', 'White blocks and flying pixels.'),
  ]),
  GameInfo('pairs', 'Pairs', 'Remember where every face is.', pairsIcon, PairsGame.new, rules: [
    ('LOOK', 'All cards show for a moment. Memorise them.'),
    ('TAP', 'Flip two cards. Matching faces stay open.'),
    ('BONUS', 'Matches in a row build a combo.'),
    ('AVOID', 'Running out of time. Levels get bigger.'),
  ]),
  GameInfo('lanes', 'Lanes', 'Weave through traffic.', lanesIcon, LanesGame.new, rules: [
    ('TAP', 'Left half moves left, right half moves right.'),
    ('GOAL', 'Pass rows of blocks through the open lane.'),
    ('BONUS', 'Blue stars and last-second dodges.'),
    ('AVOID', 'Blocks. Speed keeps climbing.'),
  ]),
  GameInfo('bricks', 'Bricks', 'Smash every wall.', bricksIcon, BricksGame.new, rules: [
    ('DRAG', 'Move the paddle. First touch launches the ball.'),
    ('GOAL', 'Break all bricks. Where the ball hits the paddle sets its angle.'),
    ('BONUS', 'Blue drops: wide paddle or extra balls.'),
    ('LIVES', 'Three hearts. Losing every ball costs one.'),
  ]),
  GameInfo('timing', 'Zone', 'Stop the cursor in the zone.', timingIcon, TimingGame.new, rules: [
    ('TAP', 'When the cursor is inside the orange zone.'),
    ('BONUS', 'Hit the blue centre for PERFECT and combos.'),
    ('NEXT', 'The zone moves and shrinks, the cursor speeds up.'),
    ('AVOID', 'Missing the zone ends the run.'),
  ]),
  GameInfo('echo', 'Echo', 'Repeat the growing pattern.', echoIcon, EchoGame.new, coinDiv: 2, rules: [
    ('WATCH', 'Pads light up one after another.'),
    ('TAP', 'Repeat the same order.'),
    ('NEXT', 'Each round adds one step and plays faster.'),
    ('AVOID', 'One wrong pad ends the run.'),
  ]),
  GameInfo('climb', 'Climb', 'Race up the tower.', climbIcon, ClimbGame.new, rules: [
    ('TAP', 'Tap a side to move there and climb one step.'),
    ('GOAL', 'Keep climbing. Each step refills the timer bar.'),
    ('BONUS', 'Tap fast for FAST bonus. Every 10th step pays more.'),
    ('AVOID', 'Branches on your side, and an empty timer.'),
  ]),
  GameInfo('sums', 'Sums', 'Quick maths under pressure.', sumsIcon, SumsGame.new, rules: [
    ('TAP', 'RIGHT if the sum is correct, WRONG if not.'),
    ('NEXT', 'Bigger numbers, then minus, then times.'),
    ('BONUS', 'Every 5 in a row is a streak bonus.'),
    ('AVOID', 'A wrong answer or the timer running out.'),
  ]),
  GameInfo('odd', 'Odd One', 'Spot the difference.', oddIcon, OddGame.new, rules: [
    ('TAP', 'The one picture that is not like the others.'),
    ('NEXT', 'The grid grows and the difference gets smaller.'),
    ('BONUS', 'Fast finds score extra.'),
    ('AVOID', 'Wrong taps cost time.'),
  ]),
  GameInfo('flip', 'Flip', 'Switch off every light.', flipIcon, FlipGame.new, coinDiv: 2, rules: [
    ('TAP', 'A tile flips itself and its 4 neighbours.'),
    ('GOAL', 'Turn every tile dark to clear the level.'),
    ('BONUS', 'Clear in the fewest moves for PERFECT.'),
    ('AVOID', 'Running out of moves.'),
  ]),
  GameInfo('sweep', 'Sweep', 'Clear the field without a boom.', sweepIcon, SweepGame.new, coinDiv: 3, rules: [
    ('TAP', 'Dig a tile. Numbers count bombs touching it.'),
    ('HOLD', 'Press and hold to plant a flag.'),
    ('GOAL', 'Open every safe tile to clear the board.'),
    ('AVOID', 'Digging a bomb.'),
  ]),
  GameInfo('slide', 'Slide', 'Put the picture back together.', slideIcon, SlideGame.new, coinDiv: 2, rules: [
    ('LOOK', 'See the full picture, then it scrambles.'),
    ('TAP', 'A tile next to the gap to slide it in.'),
    ('BONUS', 'Faster solves earn more.'),
    ('AVOID', 'The countdown running out.'),
  ]),
  GameInfo('reflex', 'Reflex', 'How fast are you really?', reflexIcon, ReflexGame.new, coinDiv: 3, rules: [
    ('WAIT', 'Keep your finger ready while it says WAIT.'),
    ('TAP', 'The instant the screen turns blue.'),
    ('GOAL', '5 rounds. Faster reactions score more.'),
    ('AVOID', 'Tapping too soon. Two strikes ends it.'),
  ]),
];
