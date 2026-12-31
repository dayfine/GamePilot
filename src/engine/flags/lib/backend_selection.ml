open Engine_run

let switch ~serial ~capture ~fourcc ~replay mode =
  match (serial, capture, replay, mode) with
  | Some s, Some device, None, Checkpoint_trials.(Testing | Verification) ->
      let frames = Daemon_process.Capture { device; fourcc } in
      Ok (Daemon_process.Switch { serial = Some s; frames })
  | None, None, Some video, Testing ->
      Ok (Daemon_process.Switch { serial = None; frames = Replay video })
  | None, None, Some _, Verification ->
      Error "--replay runs only --mode testing"
  | _ ->
      Error
        "--backend switch needs --serial and --capture, or --replay alone (a \
         dry run on the fake board)"

let mgba ~mgba_port ~serial ~capture ~replay ~close_game =
  if serial <> None || capture <> None || replay <> None then
    Error "--serial, --capture and --replay need --backend switch"
  else if close_game then Error "--close-game needs --backend switch"
  else Ok (Daemon_process.Mgba { port = mgba_port })

let select ~backend ~mgba_port ~serial ~capture ~fourcc ~replay ~close_game mode
    =
  if Option.is_some fourcc && Option.is_none capture then
    Error "--capture-fourcc needs --capture"
  else if backend = "mgba" then
    mgba ~mgba_port ~serial ~capture ~replay ~close_game
  else if backend = "switch" then switch ~serial ~capture ~fourcc ~replay mode
  else Error ("bad --backend " ^ backend)
