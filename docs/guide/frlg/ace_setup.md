# ACE Setup

The first half of arbitrary code execution (ACE) in FireRed and LeafGreen, after the Mail Glitch: it
puts the glitch Pokémon the ACE payloads run through (species 0x0351, from pomeg-letterbombers'
Post-E4 route) in Box 3 slot 1. The second half, which runs code through it, is [ACE](ace.md).

**What you get.** A male Lv 100 Pokémon with a ? picture and a garbled name in Box 3 slot 1, and
beside it in slot 2 the Magikarp the program bought (if Magikarp was seen already, the Pokémon it
took from the PC). Magikarp counts as seen, the member that held no Mail is in the PC, and the
party ends as the five members holding Mail.

<!-- generated:backends -->
Runs on: mGBA, the Switch (in its GBA app).
<!-- /generated -->

## Before you start

What the save needs:

- The Mail Glitch active: all six party mail records taken (Mail Glitch through
  08-activate-and-verify).
- The game cleared (the Hall of Fame entered): the move word groups unlock then.
- Box 3 slots 1 and 2 empty: the ? Mail writes over slot 1, and the swap partner goes to slot 2.
- Box 1 still named BOX1, or renamed and with the **Stars** wallpaper: the program counts the boxes
  from it to find Box 3. No other renamed box may have Stars.
- Magikarp seen, for the word MAGIKARP. The program buys one ($500) unless the Pokédex already
  has it seen.
- A party member whose mail index is 0xFF (it has not held Mail since it joined), to receive the
  Retro Mail so the ? Mail opens. The bought Magikarp is that member; when Magikarp is already
  seen, the program withdraws the first Pokémon holding nothing in the PC's box instead (any
  species), which is one too.
- A free party slot for it: the program puts the member holding no Mail in the PC.
- A member that knows Fly, a Retro Mail in the bag, and $500 (or, with Magikarp seen, a Pokémon
  in the box the PC opens on).
- Standing anywhere outdoors where Fly works, such as outside the Dept. Store where Mail Glitch 08
  ends.

The member in slot `fly_slot` (`--options fly_slot=N`) flies, and the deposit takes the one holding no Mail (MIMIEN on the
Mail Glitch save). What the pre-flight checks (generated from the plan):

<!-- generated:needs 01-buy-magikarp -->
- the Hall of Fame entered
- a member holds no Mail (pc_deposit)
- a member knows fly (fly)
- the thunder badge (fly)
- at the start, anywhere outdoors where Fly works
<!-- /generated -->

## Running it

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `game` | firered \| leafgreen | default `firered` | the game played: its tile on the Switch HOME |
| `fly_slot` | 1 to 6 | optional | party slot (from 1) of the member that flies; without it the first member whose moves include FLY flies; each Fly checks its menu lists FLY |
<!-- /generated -->

Each Fly uses the member in party slot `fly_slot`, so give `--options fly_slot=N` (the slot of the
member that knows Fly) with the commands below. Every Fly checks that the member's menu lists FLY and
stops at once (`fly_slot_no_fly`) if not; a run without the option stops at its first Fly
(`fly_slot_unset`).

<!-- generated:commands -->
```sh
# mGBA: each checkpoint three times from its start state, two must pass
sh run/run_checkpoints_on_mgba.sh frlg.ace_setup --from 01-buy-magikarp --to 02-write-ace-mail --mode verification

# the Switch: check the save first, then run (each checkpoint once, saved when it passes)
sh run/run_checkpoints_on_switch.sh frlg.ace_setup --from 01-buy-magikarp --to 02-write-ace-mail --preflight-only
sh run/run_checkpoints_on_switch.sh frlg.ace_setup --from 01-buy-magikarp --to 02-write-ace-mail
```
<!-- /generated -->

On mGBA the start state is `01-buy-magikarp.start.ss` in `GAMEPILOT_STATES`: the state Mail
Glitch 08-activate-and-verify ends in, walked out of the Dept. Store (Fly works only outdoors).
`02-write-ace-mail.start.ss` is 01's end, below the Route 4 Center's PC.

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-buy-magikarp | Below the Route 4 Pokemon Center's PC with a party member holding no Mail in slot 6: from anywhere outdoors, fly there, put the member holding no Mail in the PC, and buy a Magikarp from the salesman, or, when Magikarp is already seen, withdraw a Pokemon from the PC |
| 02-write-ace-mail | The ? Mail written BULK UP / CAPABLE / KARATE CHOP / MAGIKARP: species 0x0351 in Box 3 slot 1 |

<!-- plans: 65cf53b1caa5 -->
<!-- /generated -->

In plain words:

1. Flies to the Route 4 Pokémon Center and puts MIMIEN in the PC. Then it buys a Magikarp from
   the man by the door ($500) and walks back to the PC: the Magikarp joins the party in slot 6,
   and with it Magikarp counts as seen. When the Pokédex already has Magikarp seen (the man sells
   only one per save), it withdraws the first Pokémon holding nothing from the PC's box into slot 6 instead. Either
   way it checks that slots 1-5 hold Mail and slot 6 holds nothing.
2. Opens the PC and checks that Box 3 slots 1 and 2 are empty, before anything is written. If it
   cannot tell which box is Box 1, it stops here and says which wallpaper to set.
3. Gives slot 6 a Retro Mail. Every party mail record is in use, so the game opens the
   "? Mail", nine fields of `???`. It writes `BULK UP / CAPABLE / KARATE CHOP / MAGIKARP`, reads
   every word back, and only then confirms. This is the step that cannot be undone.
4. Opens the PC again: Box 3 slot 1 now shows a male Lv 100 Pokémon.
5. Puts slot 6's Pokémon in Box 3 slot 2, the partner `frlg.ace` swaps with, and checks that the
   party is the five members holding Mail.

## How long it takes

About four minutes on mGBA at normal speed.

## When it stops

Nothing is confirmed until every word reads right, and nothing is saved until a checkpoint passes,
so a stopped run changes nothing. On mGBA every run starts again from the saved start state; the
second checkpoint's (below the PC, slot 6 filled) is the backup from before the ? Mail. On the
Switch the program goes back to the last save, which is 01's end when 02 stops.

<!-- generated:preflight 01-buy-magikarp -->
| Resume from | The pre-flight checks |
|---|---|
| 01-buy-magikarp | the Hall of Fame entered; a member holds no Mail (pc_deposit); a member knows fly (fly); the thunder badge (fly); at the start, anywhere outdoors where Fly works |
<!-- /generated -->

## Known limits

- English games only. On mGBA it is proven on FireRed 1.1; LeafGreen on mGBA is not tested.
- On the Switch, 02-write-ace-mail passed on LeafGreen (console A, 2026-12-24). 01-buy-magikarp
  itself has not run there: that save bought its Magikarp with another plan.
- With Magikarp seen, the withdrawn Pokémon is the first holding nothing in the box the PC
  opens on (PKMN DATA names its item otherwise); other boxes are not looked in.
- With MIMIEN in the PC, the Mail Glitch's item duplication goes through the ? Mail: its editor
  shows BULK UP, not ABRA.
- Box 3 is told by its default Desert wallpaper; a changed wallpaper stops the check.
- The species itself is not read from the screen: the check is the level, the gender and that the
  slot is filled.

## How it works

The route is pomeg-letterbombers'
[FRLG non-JPN Post-E4 route](https://pomeg-letterbombers.github.io/pokemon-ace-notes/frlg-non-jpn-post-e4-route/);
this program is step 1 of the dex collection build order (issue #15,
`docs/roadmap/frlg-ace-balls.md`).

**The ? Mail.** Giving Mail looks for a free party mail record (pret `GiveMailToMon`). With all
six taken it finds none and leaves the member's mail index as it was, and the editor opens on that
record. For a member with index 0xFF that is the save's record 0xFF, which lies on Box 3 slot 1.

**The words.** The message's first four words become that slot's personality (0x162E2753) and OT
ID (0x2A812402), so the slot decrypts as species 0x0351. MAGIKARP comes from the POKéMON group,
which lists only the species seen; MOVE 1 and MOVE 2 unlock with the game cleared.

**Why a member goes to the PC.** On the Mail Glitch save five members hold the filler mails and
MIMIEN still points at the leaked record 0, so no member has index 0xFF and the party is full. The
PC refuses a member holding Mail, so MIMIEN is the one deposited, and its stale index ends there.
A Pokémon that comes out of the PC gets index 0xFF (pret `BoxMonToMon`), so when no Magikarp is
for sale a withdrawn one serves.

**The pieces.** `Easy_chat_entry` writes words into the mail editor: the cursor goes down a row
at a time until its row shows the word, and each field is read back. The word lists are
`Frlg_text.Easy_chat_words`, extracted from pret. `Pc_box` walks from the PC to the MOVE POKéMON
box screen and back, one look at a time. `Ace_mail`'s `check_box_slot` moves the hand to the slot
and reads the box: its wallpaper, the PKMN DATA panel, the level and the male mark.

`Pc_withdraw` walks the box's slots until PKMN DATA names a species and no item, and withdraws it.

**Reader headroom.** The colour readers' thresholds and their headroom on 16 mGBA frames, each
under nine colour shifts, are in `src/games/pokemon/frlg/readers/test/test_ace_readers.ml`. The word
arrow and the hand shadow are the thin ones; both are confirmed by a second read.

**For the execution program.** It needs a naming-screen typer (the payload is the box names) and
the trigger: MOVE POKéMON, SELECT for Relocate mode, swap any Pokémon with the 0x0351 twice. Box 13
slot 7 and every slot after it must be empty. Codes depend on the version (proven on BPRE 1.1),
and renamed boxes keep their wallpapers, so a box title reader is still missing.
