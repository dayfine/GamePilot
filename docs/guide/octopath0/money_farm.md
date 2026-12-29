# Money Farm

Takes money from one rich enemy of *Octopath Traveler 0* and escapes, again and again, healing the
party on the ship between rounds, until enough rounds have paid.

<!-- generated:backends -->
Runs on: the Switch.
<!-- /generated -->

## Before you start

- The game in Traditional Chinese, standing on the ship just south of the island whose cave holds
  the crowned octopus (獰猛的國王章魚人), saved there by the game itself.
- The party in this position; the program puts it back this way after healing.

  | Row | Front | Back |
  |---|---|---|
  | 1 | 畢烏斯, the healer | 席亞莎, who revives |
  | 2 | Kosmos, who nets the octopus | 海德妮, in reserve |
  | 3 | 歐爾貝克, who taunts it | 克爾薩斯, the thief, who escapes |
  | 4 | 芬恩, who takes the money | 黛麗緹雅, in reserve |

- Skills in these rows: 歐爾貝克 挑釁 and Kosmos 黏著捕網 fourth in 自己的技能; 畢烏斯 BP傳遞 first and
  芬恩 收錢 second in 學會的技能; 畢烏斯 恢復魔法 and 席亞莎 復活處理 first in 恢復技能.
- The Switch's capture must be the whole 1920x1080 picture.

## Options

<!-- generated:options -->
Give each as `--options KEY=VALUE`:

| Key | Values | When not given | What it chooses |
|---|---|---|---|
| `rounds` | 1 to 9999 | default `75` | The rounds to play: each must take the money and end on the ship, so a round that ends in a reset does not count. |
| `money` | 1 to 9999999 | optional | Stop once this much money has been earned in the run. |
<!-- /generated -->

## Running it

<!-- generated:commands -->
```sh
# the Switch: each checkpoint once, from where the console is
cd src && opam exec -- dune exec -- gamepilot run octopath0.money_farm --from 01-farm-money --to 01-farm-money --mode testing --backend switch --serial PORT --capture DEVICE \
    --watch
```
<!-- /generated -->

## What happens

<!-- generated:checkpoints -->
| Checkpoint | What its plan does |
|---|---|
| 01-farm-money | From the ship south of the octopus's island: take its money again and again, ending on the ship |

<!-- plans: 5ccc17092c37 -->
<!-- /generated -->

1. Opens the ship's menu, reads the money and everyone's HP and SP, and heals: revives the fallen,
   heals the front, and brings a hurt back member to the front for it and home again. A healer short
   of SP is given a 恢復SP的李子 from the bag, and a fallen 席亞莎 a 復活的橄欖.
2. Lands on the island and walks to the octopus.
3. In the battle 歐爾貝克 taunts it, Kosmos nets it, 畢烏斯 passes BP to 芬恩, and 芬恩 takes the money
   with the skill boosted to MAX.
4. Once paid, 克爾薩斯 comes in on the third row and escapes. A failed escape costs the party the rest
   of the turn; it is tried again on the next one.
5. Walks back to the ship, where the game saves, and starts over.
6. Stops after `rounds` paid rounds, or once `money` is earned.

The battle is given up and the game restarted from its last save when 芬恩 falls before moving, when
taking the money fails, when more than three members have fallen, or when the landing, the walk, the
battle or the way back does not go as planned (a wild battle on the walk, for one). Such a round does
not count.

Each round leaves one line in the log: whether it paid or why it was reset, the members down, the SP
spent, the items used, and the totals so far. With `--watch` the page's Counters card shows the rounds
paid and played, the resets by reason, the items used, the money earned and the minutes per paid round.

## When it stops

- The bag shows none of the item a healer needs. Bring 恢復SP的李子 (the small ones, 40 SP each): a
  round costs between 24 SP, with nobody down, and about 110 SP, with three down.
- Five resets in a row.
- A page of the ship's menu does not show where it should, or a restart does not end on the ship: it
  stops there and says which.

## How it works

`Octopath0_money_farm.Money_farm` decides the rounds, `Octopus_battle` and `Octopus_tactics` play the
battle, `Reset_rule` gives it up, and `Octopath0_actions` heals, walks and restarts. The walks are
timed legs from a recorded hand drive (`src/games/octopath0/assets/walks/`), checked by a landmark at
each end.
