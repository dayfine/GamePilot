module Input = Sv_actions.Story_input
module Walk = Sv_rules.Walk_args

let ( let* ) = Result.bind
let refused_close_limit_ms = 10_000

let check_mounted (steps : Story_walk.game_steps) ~log =
  if not (steps.read_screen ()).dialog then Ok ()
  else (
    log "a dialog after Plus: the game refused the ride here.";
    let* () =
      Story_walk.mash_until_overworld ~button:Wire.B steps
        ~limit_ms:refused_close_limit_ms
    in
    Error
      (steps.failed "mount_refused"
         "mount refused: the game showed a dialog after Plus instead of \
          mounting (no ride here)."))

let change (steps : Story_walk.game_steps) ~log ~(from : Walk.travel)
    ~(into : Walk.travel) =
  match (Walk.mounted from, Walk.mounted into) with
  | false, false | true, true -> Ok ()
  | false, true ->
      log ("by " ^ Walk.travel_name into ^ ": Plus.");
      Input.mount steps.submit;
      check_mounted steps ~log
  | true, false ->
      log "by on_foot: Plus.";
      Input.dismount steps.submit;
      Ok ()

let dismount_release_ms = 1500

let dismount (steps : Story_walk.game_steps) ~log =
  log "dismount: Plus.";
  Input.dismount ~release_ms:dismount_release_ms steps.submit
