module Input = Sv_actions.Story_input

type game_steps = {
  read_screen : unit -> Story_walk.screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

type timing = { watch_ms : int; quiet_ms : int; limit_ms : int }

let timing = { watch_ms = 4_000; quiet_ms = 3_000; limit_ms = 60_000 }
let poll_ms = 400
let ms_per_s = 1000
let quiet (s : Story_walk.screen) = s.overworld && not s.dialog
let elapsed_since steps t ms = steps.now () -. t >= float_of_int ms

let not_over steps =
  Error
    (steps.failed "after_win_dialog_not_over"
       (Printf.sprintf "the dialog after a wild win did not end in %d s."
          (timing.limit_ms / ms_per_s)))

let rec go_through steps ~start ~quiet_since =
  let s = steps.read_screen () in
  if not (quiet s) then
    if elapsed_since steps start timing.limit_ms then not_over steps
    else (
      Input.press steps.submit Wire.B;
      go_through steps ~start ~quiet_since:None)
  else
    match quiet_since with
    | Some t when elapsed_since steps t timing.quiet_ms -> Ok ()
    | _ ->
        let since = Option.value quiet_since ~default:(steps.now ()) in
        Input.wait steps.submit poll_ms;
        go_through steps ~start ~quiet_since:(Some since)

let rec watch steps ~start =
  if (steps.read_screen ()).dialog then (
    steps.log "a dialog after the win (an evolution?); going through it with B.";
    go_through steps ~start ~quiet_since:None)
  else if elapsed_since steps start timing.watch_ms then Ok ()
  else (
    Input.wait steps.submit poll_ms;
    watch steps ~start)

let clear steps = watch steps ~start:(steps.now ())

let clear_dialog steps =
  steps.log
    "a dialog over the overworld (a late evolution?); going through it with B.";
  go_through steps ~start:(steps.now ()) ~quiet_since:None
