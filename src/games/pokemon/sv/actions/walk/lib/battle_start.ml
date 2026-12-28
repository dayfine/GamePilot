module Input = Sv_actions.Story_input

type screen = Story_walk.screen = { dialog : bool; overworld : bool }

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
  walk_forward_until_overworld_gone : limit_ms:int -> bool;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let walk_limit_ms = 40_000
let battle_wait_ms = 60_000

(* The fork's A on a dialog box while it walks to a battle: 160 ms held, 160 ms
   after. *)
let dialog_press : Input.press_timing = { hold = 160; release = 160 }
let ms_per_s = 1000
let is_overworld s = s.overworld && not s.dialog

let not_started steps message =
  Error (steps.failed "battle_not_started" message)

let rec await steps ~deadline =
  let s = steps.read_screen () in
  if Option.is_some (steps.read_battle_slot ()) then (
    steps.log "the battle's menu shows: the walk ends in the battle.";
    Ok Sv_actions.Walk_interrupt.Battle_started)
  else if is_overworld s then Ok Sv_actions.Walk_interrupt.Continue
  else if steps.now () >= deadline then
    not_started steps
      (Printf.sprintf "no battle menu within %d s of the minimap going."
         (battle_wait_ms / ms_per_s))
  else (
    if s.dialog then Input.press_with dialog_press steps.submit Wire.A
    else Input.wait steps.submit Input.poll_ms;
    await steps ~deadline)

let await_battle steps =
  steps.log "the minimap is gone: waiting for the battle.";
  await steps ~deadline:(steps.now () +. float_of_int battle_wait_ms)

let check_interrupt steps () =
  if is_overworld (steps.read_screen ()) then
    Ok Sv_actions.Walk_interrupt.Continue
  else await_battle steps

let walk_on steps ~deadline =
  let left_ms = int_of_float (deadline -. steps.now ()) in
  if left_ms <= 0 then
    not_started steps
      (Printf.sprintf "no battle within %d s of walking forward."
         (walk_limit_ms / ms_per_s))
  else (
    ignore (steps.walk_forward_until_overworld_gone ~limit_ms:left_ms : bool);
    Ok ())

let until_battle steps =
  let deadline = steps.now () +. float_of_int walk_limit_ms in
  let rec go () =
    if Option.is_some (steps.read_battle_slot ()) then Ok ()
    else if is_overworld (steps.read_screen ()) then
      Result.bind (walk_on steps ~deadline) go
    else
      match await_battle steps with
      | Ok Sv_actions.Walk_interrupt.Battle_started -> Ok ()
      | Ok (Sv_actions.Walk_interrupt.Continue | Talk_started | Battle_over) ->
          go ()
      | Error _ as e -> e
  in
  go ()

let forward_until_overworld_gone ~race ~limit_ms =
  match Wire.stick 0. 1. with
  | Error _ -> false
  | Ok s ->
      race
        [ Wire.press ~left_stick:s ~hold_ms:limit_ms ~cooldown_ms:0 [] ]
        ~stop:(fun s -> not s.overworld)

let story_game_steps (battle : Walk_wild_battle.game_steps) ~race =
  {
    read_screen =
      (fun () ->
        let s = battle.read_screen () in
        { dialog = s.dialog; overworld = s.overworld });
    read_battle_slot = battle.read_battle_slot;
    walk_forward_until_overworld_gone = forward_until_overworld_gone ~race;
    submit = battle.submit;
    now = battle.now;
    failed = battle.failed;
    log = battle.log;
  }
