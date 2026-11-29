module H = Screen_graph.Held_screen
module Hud = Bdsp_readers.Battle_hud
module CS = Pokemon_catch.Catch_state

let hud_bars m =
  if Hud.classify_screen m = Hud.Action_menu then
    Some (Hud.foe_hp_ratio m, Hud.player_hp_ratio m)
  else None

let settled_menu ~settle_ms ~timeout_ms first =
  let settled = H.held settle_ms hud_bars in
  if Option.is_some (settled first) then Some first
  else
    match Effects.await ~timeout_ms (fun m -> Option.is_some (settled m)) with
    | Effects.Holds m -> Some m
    | Effects.Timeout -> None

let state_of ~status_cycle_ms ~turn ~active_slot ~balls_thrown m =
  CS.observed ~turn ~active_slot ~active_hp_ratio:(Hud.player_hp_ratio m)
    ~foe_hp_ratio:(Hud.foe_hp_ratio m)
    ~foe_status:(Battle_foe_status.sample ~cycle_ms:status_cycle_ms m)
    ~balls_thrown

let read ~settle_ms ~timeout_ms ~status_cycle_ms ~turn ~active_slot
    ~balls_thrown first =
  Option.map
    (state_of ~status_cycle_ms ~turn ~active_slot ~balls_thrown)
    (settled_menu ~settle_ms ~timeout_ms first)
