module Input = Sv_actions.Story_input

let ( let* ) = Result.bind

type screen = Story_walk.screen = { dialog : bool; overworld : bool }

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let run_slot = 3
let walk_battle_detect_ms = 12_000
let ride_battle_detect_ms = 20_000
let flee_limit_ms = 30_000
let flee_step_wait_ms = 400

let step_toward_run steps slot =
  if slot = run_slot then Input.press steps.submit Wire.A
  else if slot = 0 then Input.press steps.submit Wire.Up
  else Input.press steps.submit Wire.Down

let flee_step steps s =
  match steps.read_battle_slot () with
  | Some slot -> step_toward_run steps slot
  | None ->
      if s.dialog then Input.press steps.submit Wire.A
      else Input.wait steps.submit flee_step_wait_ms

let rec flee_until_overworld steps ~deadline =
  let s = steps.read_screen () in
  if s.overworld then (
    steps.log "fled wild battle; back in the overworld.";
    Ok Map_walk.Fled)
  else if steps.now () >= deadline then
    Error
      (steps.failed "flee_failed"
         "could not flee wild battle back to the overworld within 30 s.")
  else (
    flee_step steps s;
    flee_until_overworld steps ~deadline)

let rec resolve_non_overworld steps ~expect_talk ~deadline =
  let s = steps.read_screen () in
  if s.overworld then Ok Map_walk.Continue
  else if expect_talk && s.dialog then Ok Map_walk.Talk_started
  else if Option.is_some (steps.read_battle_slot ()) then (
    steps.log "wild battle interrupted the walk; fleeing.";
    let deadline = steps.now () +. float_of_int flee_limit_ms in
    flee_until_overworld steps ~deadline)
  else if steps.now () >= deadline && expect_talk then Ok Map_walk.Talk_started
  else if steps.now () >= deadline then
    Error (steps.failed "flee_failed" "no battle menu after ride interrupt.")
  else (
    Input.wait steps.submit flee_step_wait_ms;
    resolve_non_overworld steps ~expect_talk ~deadline)

let check_interrupt steps ~ride ~expect_talk () =
  let s = steps.read_screen () in
  if expect_talk && s.dialog then Ok Map_walk.Talk_started
  else if s.overworld then Ok Map_walk.Continue
  else
    let ms = if ride then ride_battle_detect_ms else walk_battle_detect_ms in
    resolve_non_overworld steps ~expect_talk
      ~deadline:(steps.now () +. float_of_int ms)

let fled steps =
  if (steps.read_screen ()).overworld then false
  else
    match check_interrupt steps ~ride:true ~expect_talk:false () with
    | Ok Map_walk.Fled -> true
    | _ -> false

let rec retry steps ~flees_left ~after_flee f =
  match f () with
  | Ok () -> Ok ()
  | Error _ as err when flees_left <= 0 || not (fled steps) -> err
  | Error _ ->
      let* () = after_flee () in
      retry steps ~flees_left:(flees_left - 1) ~after_flee f
