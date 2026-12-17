# Roadmap plans after the Mail Glitch

`docs/roadmap.md` covers the Mail Glitch (S0/S1). These pages are the plans that come after it,
carried over from the C++ fork (`dayfine/Arduino-Source`, its `agents` notes branch and its draft
PRs) where a plan exists, and written fresh where none does. Each page has one GitHub issue; the
issue tracks the work, the page holds the plan. Slices S2-S4 are the ones in
`docs/design/Layered-Automation-Stack.md` section 9.

| Item | Page | Issue | Slice | Prior plan on the fork |
|---|---|---|---|---|
| A. FRLG after the Elite Four | [frlg-post-e4.md](frlg-post-e4.md) | [#16](https://github.com/dayfine/GamePilot/issues/16) | S4 | yes, per milestone below |
| A1. Rare Candies: duplicate, then level | [frlg-rare-candy-leveling.md](frlg-rare-candy-leveling.md) | [#10](https://github.com/dayfine/GamePilot/issues/10) | S4 | partly (duplication only) |
| A2. Sevii Islands story | [frlg-sevii-islands.md](frlg-sevii-islands.md) | [#11](https://github.com/dayfine/GamePilot/issues/11) | S4 | yes (table rows) |
| A3. ACE: Master Balls and Luxury Balls | [frlg-ace-balls.md](frlg-ace-balls.md) | [#12](https://github.com/dayfine/GamePilot/issues/12) | S4 | yes (outline) |
| A4. Legendaries | [frlg-legendaries.md](frlg-legendaries.md) | [#13](https://github.com/dayfine/GamePilot/issues/13) | S4 | yes |
| A5. Wild and static RNG port | [frlg-rng-port.md](frlg-rng-port.md) | [#14](https://github.com/dayfine/GamePilot/issues/14) | S4 | partly (decisions only) |
| A6. Dex collection, FireRed exclusives first | [frlg-dex-exclusives.md](frlg-dex-exclusives.md) | [#15](https://github.com/dayfine/GamePilot/issues/15) | S4 | yes |
| A7. AutoStory with Charmander, for Suicune | [frlg-autostory-charmander.md](frlg-autostory-charmander.md) | none yet | S4 | no |
| A8. Egg RNG, shiny Day Care eggs | [frlg-egg-rng.md](frlg-egg-rng.md) | [#601](https://github.com/dayfine/GamePilot/issues/601) | S4 | partly (C++ code, no target search) |
| B. SwSh: story to the DLC | [swsh-dlc-access.md](swsh-dlc-access.md) | [#17](https://github.com/dayfine/GamePilot/issues/17) | new | yes |
| C. BDSP legendary RNG | [bdsp-legendary-rng.md](bdsp-legendary-rng.md) | [#18](https://github.com/dayfine/GamePilot/issues/18) | S2 | yes |
| D. BDSP Underground mining | [bdsp-underground-mining.md](bdsp-underground-mining.md) | [#19](https://github.com/dayfine/GamePilot/issues/19) | new | no |
| E. SV isolated shiny hunts | [sv-isolated-shiny.md](sv-isolated-shiny.md) | [#20](https://github.com/dayfine/GamePilot/issues/20) | S3 | yes (research + prototype) |
| F. SV Snacksworth legendaries | [sv-snacksworth-legendaries.md](sv-snacksworth-legendaries.md) | [#21](https://github.com/dayfine/GamePilot/issues/21) | S3 | yes (research: [plan](sv-snacksworth/plan.md), [routes](sv-snacksworth/routes.md)) |
| G. PLZA story port | [plza-autostory-port.md](plza-autostory-port.md) | [#22](https://github.com/dayfine/GamePilot/issues/22) | new | yes (C++ code) |
| H. SwSh: story from Wedgehurst to the eighth badge | [swsh-autostory-gyms.md](swsh-autostory-gyms.md) | none yet | new | no |
| I. SV: walking past wild Pokémon without a battle | [sv-wild-pokemon-avoidance.md](sv-wild-pokemon-avoidance.md) | [#1719](https://github.com/dayfine/GamePilot/issues/1719) | S3 | no (the fork uses a trained detector there and fights every battle) |

The [SV AutoStory port plan](sv-autostory-port.md) covers the base game, both DLC stories and
Perrin’s Paradox catches. Its SV readers and actions also serve items E and F.

Item I serves that port's Area Zero checkpoints first; its design is
[SV-Wild-Pokemon-Avoidance.md](../design/sv/SV-Wild-Pokemon-Avoidance.md). The Area Zero walk keeps its
issue log and lessons in [sv-area-zero-on-foot.md](sv-area-zero-on-foot.md), and its handoff
(where the work stopped, and where everything lives) in [sv-area-zero-handoff.md](sv-area-zero-handoff.md).

Rules every item follows (from `docs/roadmap.md` and R21): ports are transparent (same behaviour and
timings as the C++, each module names its C++ source), mGBA first where the game runs there, the
Switch in the end, and every live failure becomes a replay test before the fix.
