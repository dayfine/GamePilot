# FRLG AutoStory Variant Testing Matrix (mGBA)

Tracks mGBA verification status for each `frlg.autostory` route variant (`starter` x `use_mail_glitch` x game version).

Because all Mail Glitch routes share the exact same plans from `11.04-candy-and-party-reset` through `20.06-league-champion-hof` (Lv 100 Lapras carry), any starter that reaches `11.03-safari-zone-surf-and-teeth` cleanly inherits verification of the shared tail unless a change touches `11.04`–`20.06`.

## Variant matrix

| Game | Starter | Mode (`--options`) | Early / mid (`01.01`–`11.03`) | Shared tail (`11.04`–`20.06`) | Notes / open checks |
|---|---|---|---|---|---|
| FireRed | Squirtle | Glitchless (`starter=squirtle,use_mail_glitch=false`) | Verified | Verified (`12.01`–`20.06`) | Baseline PokéGuy speedrun route; `06.01` now sells 3 Nuggets instead of 2 (shared). |
| FireRed | Squirtle | Mail Glitch (`starter=squirtle,use_mail_glitch=true`) | Verified (2026-12-13) | Inherited from shared Mail Glitch tail | Wired `routes/squirtle_mail_glitch.json` + default-mode Repels (`03.03`, `04.05`, `08.01`), `04.06` poison cure, `05.01`/`05.02c` Cerulean Mart split, and on-foot `11.03` (3/3). |
| FireRed | Charmander | Mail Glitch (`starter=charmander,use_mail_glitch=true`) | Verified (2026-12-13) | Verified (2026-12-13) | Spot-check `08.03` -> `09.01` without early Erika (moved post-Blaine in `#1592`) and unified `14.03`–`14.04b` -> `18.01`. |
| FireRed | Bulbasaur | Mail Glitch (`starter=bulbasaur,use_mail_glitch=true`) | Verified (2026-12-13, pre-cleanup) | Inherited from shared Mail Glitch tail | Re-verify `03.03`–`05.01`, `08.01`, and `10.01` (Route 7 Pidgey Fly) after `#1592` removed Mt. Moon/Rock Tunnel Repel branches and redundant Spearow. |
| LeafGreen | Squirtle / Charmander / Bulbasaur | Mail Glitch / Glitchless | Not started | Not started | Ready to test on LeafGreen mGBA (`05.09-route24-catch-oddish` removed; all routes use version-agnostic Rattata from `05.01` for Cut + `flyer_slot4` in `10.01`). |

## Shared Mail Glitch tail (`11.04`–`20.06`) status

The shared Lv 100 Lapras tail (`routes/mail_glitch/` + `use_mail_glitch` branches) passed end-to-end on mGBA during the 2026-12-12/13 Charmander run (`11.04` -> `15.01`–`17.03` -> `12.01`–`14.02b` -> `18.01`–`20.06 HoF`).

Two post-run changes need a single shared spot-check on mGBA (applies to all Mail Glitch starters at once):

- [ ] **`14.03` -> `14.04` -> `14.04b` -> `18.01` (unified post-Blaine Erika):** `#1592` moved Charmander's Erika to post-Blaine, added the `use_mail_glitch` branch skipping Rare Candies in `14.03`, and pointed `routes/mail_glitch/18.01` at `CeladonCity_PokemonCenter_1F`. Verify from `14.02b.end.ss` through `18.01.end.ss`.
- [ ] **`20.02`–`20.06` (League with `#1602` `party_moves` fix):** Once `#1602` merges, verify Lv 100 Lapras picks Ice Beam / Thunderbolt / Surf via `Attack_choice` from fresh `.start.ss` states (not slot-1 Surf fallback).

## Remaining mGBA verification queue

1. **Shared Mail Glitch spot-checks:**
   - [ ] `14.03` -> `18.01` from a post-Blaine Mail Glitch save (`14.02b.end.ss`).
   - [ ] `20.02` -> `20.06` after `#1602` merges.
2. **Charmander (`08.03` -> `09.02`):**
   - [ ] Spot-check Rocket Hideout (`09.01`–`09.02`) without early Erika XP (since Erika moved post-Blaine in `#1592`).
3. **Bulbasaur (`03.03`–`10.01`):**
   - [ ] Re-verify `03.03` -> `05.01` (no Pewter Mart / Mt. Moon Repels).
   - [ ] Re-verify `08.01a`–`08.01e` (base Rock Tunnel Repel timing).
   - [ ] Re-verify `10.01` (teaching Fly to Route 7 Pidgey instead of Spearow).
4. **Squirtle Mail Glitch (`01.01`–`11.03`):**
   - [x] Add `routes/squirtle_mail_glitch.json` and shared Repel default vs glitchless speedrun mode.
   - [x] Run `01.01` -> `11.03` on mGBA and confirm clean handoff into `11.04` (verified 2026-12-13, `11.03` 3/3).
5. **LeafGreen:**
   - [x] Drop FireRed-only `05.09-route24-catch-oddish` (use version-agnostic Rattata from `05.01` for Cut + `flyer_slot4` in `10.01`).
   - [ ] Run `01.01` -> `11.03` on LeafGreen mGBA.
