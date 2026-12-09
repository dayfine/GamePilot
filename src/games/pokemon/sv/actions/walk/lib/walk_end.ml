module Walk = Sv_rules.Walk_args

type game_steps = {
  walk : Story_walk.game_steps;
  race : Wire.command list -> stop:(Story_walk.screen -> bool) -> bool;
  battle_start : Battle_start.game_steps;
  orthworm : Orthworm_sight.game_steps;
  retry_over_wild_battle :
    (unit -> (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result;
  log : string -> unit;
}

let door_limit_ms = 20_000
let then_log steps line result = Result.map (fun () -> steps.log line) result

let push_to_talk steps push =
  then_log steps "a dialog box: the talk starts."
    (steps.retry_over_wild_battle (fun () -> push ~race:steps.race steps.walk))

let race_to_dialog ~mode ~stick ~race w =
  Story_walk.race_until_dialog ~stick ~race w mode ~limit_ms:door_limit_ms

let finish steps = function
  | None -> Ok ()
  | Some (Walk.Dialog mode) ->
      then_log steps "a dialog box: the talk starts."
        (Story_walk.until_dialog steps.walk mode ~limit_ms:door_limit_ms)
  | Some (Walk.Dialog_race { mode; stick }) ->
      push_to_talk steps (race_to_dialog ~mode ~stick)
  | Some Walk.Enter_door ->
      then_log steps "entered door (minimap gone)."
        (Story_walk.enter_door ~race:steps.race steps.walk)
  | Some Walk.Talk_probe -> push_to_talk steps Story_walk.talk_probe
  | Some Walk.Battle -> Battle_start.until_battle steps.battle_start
  | Some Walk.Orthworm_in_sight -> Orthworm_sight.until_in_sight steps.orthworm
