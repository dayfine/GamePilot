# Scarlet/Violet walks by legs

The loop for a walk over open 3D ground, as in Area Zero. The leg format and the rules of a walk are
in [SV-Route-Legs.md](../../../docs/design/sv/SV-Route-Legs.md); the test cases are listed in
[sv-walk-tests](../../../docs/research/sv-walk-tests/README.md).

**A console run confirms what the offline tests already show. It is not how a fix is tried out.**

## 1. Write the legs as a person would say them

1. Watch the walkthrough and write a short list of legs: the general direction, a landmark, a
   warning of a slope or a drop, and what ends the leg.
2. The legs are all there is. No measured points, map or timed headings steer underneath them.
   Measured places are used offline only, to grade.
3. Going on down the corridor is the default and is not written. A leg says more only where the way
   divides, the ground is wide open, or a slope hides the way.
4. Every landmark needs a reader, tested on real pictures with and without it.

## 2. After a failed walk: find the first wrong decision

1. Keep the run: pictures, wire log and story log.
2. Trace where the player truly was over the whole walk, not only at the end. The place where a walk
   gets stuck is often far from the decision that sent it there.
3. Look at the pictures at full size around the first wrong decision, and write down what the code
   read, what it decided and what was right.
4. Name one cause with the numbers that show it. "A Pokémon was in the way" is not a cause: say why
   it was seen late or passed badly.
5. Add the walk to the test list **before** writing the fix.

## 3. Backtest the fix

1. **It must fail first.** The old code has to show the failure offline. A test that passes the old
   code cannot judge the new code.
2. **Decision by decision.** Put every recorded picture of every kept walk through the old and the
   new code. Compare each heading with the true way on, and count what got better and what got
   worse.
3. **The ends of the legs too.** Report where each leg begins next to the heading score: a false end
   can look like a better heading.
4. **Whole walks.** Let the code walk through the recorded pictures, with dodges and battles, old
   code against new. A walk that leaves the recorded ground is unknown, never a pass.
5. A decision that got worse is explained or fixed. A better average does not excuse it.
6. A changed reader is run on the pictures again: stored readings hold what the old reader saw.

The backtest's scripts and recorded pictures are on one machine, not in this repo.

## 4. Fix

- One cause, one change. Prefer removing a rule to adding one, and measuring to a fixed number.
- "Keep the heading" means that nothing was read. A made-up reading equal to the heading still
  steers.
- Dodging stays on. A good dodge is a slight turn made early; a sharp turn means that the Pokémon
  was believed too late, so look there first.
- The player keeps running. A dodge, a battle or a flee is an interruption, and the leg goes on
  after it.
- Each fix has a unit test that fails on the old code.

## 5. Console

1. Run when the backtest is better, the known failures pass and the suites are green.
2. One walk at a time, from the same save, without saving after it.
3. Look at the last pictures of every run, also of a pass.
4. One failure goes back to step 2. No rerun to see whether it happens again.
5. Three passes in a row finish a walk. Its legs then replace the measured route on `main`.
