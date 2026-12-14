module Walk = Sv_rules.Walk_args

type game_steps = {
  walk : Story_walk.game_steps;
  race : Wire.command list -> stop:(Story_walk.screen -> bool) -> bool;
  battle_start : Battle_start.game_steps;
  orthworm : Orthworm_sight.game_steps;
  gym_icon : Gym_icon_push.game_steps;
  objective_marker : Objective_marker_push.game_steps;
  marker_walk : Marker_walk.game_steps;
  retry_over_wild_battle :
    (unit -> (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result;
  meet_wild_battle : unit -> (bool, Engine_run.Failure.cause) result;
  log : string -> unit;
}

let door_limit_ms = 20_000
let talk_watch_ms = 3_000

(* A load seen on console (SV 19.02's tunnel) lasts 12 s; the legs' check of
   the fade may give up before its end. *)
let area_load_limit_ms = 30_000
let then_log steps line result = Result.map (fun () -> steps.log line) result

let push_to_talk steps push =
  then_log steps "a dialog box: the talk starts."
    (steps.retry_over_wild_battle (fun () -> push ~race:steps.race steps.walk))

let race_to_dialog ~mode ~stick ~race w =
  Story_walk.race_until_dialog ~stick ~race w mode ~limit_ms:door_limit_ms

let dialog_if_any steps =
  if Story_walk.talk_within steps.walk ~limit_ms:talk_watch_ms then
    steps.log "a dialog box: the talk starts."
  else
    steps.log
      "no talk came: the route's last waypoint is confirmed; this save is past \
       the scene.";
  Ok ()

let finish steps = function
  | None -> Ok ()
  | Some (Walk.Dialog mode) ->
      then_log steps "a dialog box: the talk starts."
        (Story_walk.until_dialog ~meet_battle:steps.meet_wild_battle steps.walk
           mode ~limit_ms:door_limit_ms)
  | Some (Walk.Dialog_race { mode; stick }) ->
      push_to_talk steps (race_to_dialog ~mode ~stick)
  | Some Walk.Dialog_if_any -> dialog_if_any steps
  | Some Walk.Enter_door ->
      then_log steps "entered door (minimap gone)."
        (Story_walk.enter_door ~race:steps.race steps.walk)
  | Some Walk.Area_change ->
      then_log steps "the area changed: the overworld is back."
        (Story_walk.until_overworld steps.walk ~limit_ms:area_load_limit_ms)
  | Some Walk.Talk_probe -> push_to_talk steps Story_walk.talk_probe
  | Some Walk.Battle -> Battle_start.until_battle steps.battle_start
  | Some Walk.Orthworm_in_sight -> Orthworm_sight.until_in_sight steps.orthworm
  | Some Walk.Objective_marker_shown ->
      Objective_marker_push.until_shown steps.objective_marker
  | Some Walk.Objective_marker_near ->
      Objective_marker_push.until_near steps.objective_marker
  | Some Walk.Marker_reached -> Marker_walk.until_reached steps.marker_walk
  | Some Walk.Titan_battle ->
      Objective_marker_push.at_battle steps.objective_marker
  | Some (Walk.Gym_icon_door { aim_offset_px }) ->
      then_log steps "entered the Gym's door (minimap gone)."
        (Gym_icon_push.until_door ~aim_offset_px steps.gym_icon)
