type state = {
  seen_battle : bool;
  leveled_up : bool;
  last_press_ms : float;
  no_battle_since_ms : float option;
}

let resume ~seen_battle ~leveled_up ~at_ms =
  { seen_battle; leveled_up; last_press_ms = at_ms; no_battle_since_ms = None }

let start ~at_ms = resume ~seen_battle:false ~leveled_up:false ~at_ms
let seen_battle s = s.seen_battle
let leveled_up s = s.leveled_up

type step =
  | Report of Pokemon_battle.Battle.event
  | Press of Wire.button
  | Look

let arrow_press_gap_ms = 500.
let press_gap_ms = 1500.
let stuck_text_ms = 6000.
let over_after_ms = 3000.

(* A press once the screen has held [gap_ms] since the last one. *)
let press_held ?(gap_ms = press_gap_ms) state button ~at_ms =
  if at_ms -. state.last_press_ms >= gap_ms then
    ({ state with last_press_ms = at_ms }, Press button)
  else (state, Look)

let no_battle state ~at_ms =
  if not state.seen_battle then (state, Look)
  else
    match state.no_battle_since_ms with
    | None -> ({ state with no_battle_since_ms = Some at_ms }, Look)
    | Some since when at_ms -. since >= over_after_ms ->
        (state, Report Pokemon_battle.Battle.Battle_over)
    | Some _ -> (state, Look)

(* A YES/NO: beside the player's HP box, a move to learn; under the foe's,
   "Use next POKéMON?"; with both boxes gone the battle is over and it is the
   caught Pokémon's nickname question (console B, 2026-11-30: no dex page
   before it for a species already seen). *)
let yes_no_event (facts : Battle_look.facts) =
  if facts.move_learn then Pokemon_battle.Battle.Move_learn
  else if facts.foe_box then Pokemon_battle.Battle.Use_next
  else Pokemon_battle.Battle.Battle_over

(* Text with its arrow gets a B at most once per [arrow_press_gap_ms]: an early
   B skips nothing, and one on a double battle's second action menu takes back
   the first command. Text with no arrow (a trainer's lines) runs on; it gets a
   B only once stuck for [stuck_text_ms]. An evolution after a level-up is
   reported, not pressed through. *)
let next state (facts : Battle_look.facts) ~at_ms =
  let screen = Battle_look.classify facts in
  let seen = { state with seen_battle = true; no_battle_since_ms = None } in
  match screen with
  | No_battle -> no_battle state ~at_ms
  | Action_menu -> (seen, Report Pokemon_battle.Battle.Action_menu)
  | Party_list -> (seen, Report Pokemon_battle.Battle.Switch_in)
  | Yes_no -> (seen, Report (yes_no_event facts))
  | Level_up ->
      ({ seen with leveled_up = true }, Report Pokemon_battle.Battle.Level_up)
  | Move_menu | Bag -> press_held seen Wire.B ~at_ms
  | Text_arrow -> press_held ~gap_ms:arrow_press_gap_ms seen Wire.B ~at_ms
  | Evolution when state.leveled_up ->
      (seen, Report Pokemon_battle.Battle.Evolution)
  | Evolution -> press_held ~gap_ms:stuck_text_ms seen Wire.B ~at_ms
  | Battle_text -> press_held ~gap_ms:stuck_text_ms seen Wire.B ~at_ms
