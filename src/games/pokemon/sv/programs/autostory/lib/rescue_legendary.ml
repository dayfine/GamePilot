module Input = Sv_actions.Story_input
module Failure = Engine_run.Failure
module Story_walk = Sv_walk.Story_walk

type screen = {
  dialog : Sv_readers.Dialog_box.t;
  overworld : bool;
  bag : Sv_readers.Bag_menu.t;
  battle_slot : int option;
}

let nothing =
  { dialog = No_dialog; overworld = false; bag = Closed; battle_slot = None }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
  now : unit -> float;
  log : string -> unit;
}

let ( let* ) = Result.bind
let log steps line = steps.log ("SV rescue legendary: " ^ line)

let failed kind msg =
  Failure.cause kind
    ("SV rescue legendary: " ^ msg
   ^ " Reload the save made at the checkpoint's start and run it again.")

type timings = {
  poll_ms : int;
  fall_wait_ms : int;
  dialog_press_hold_ms : int;
  dialog_press_wait_ms : int;
  cliff_quiet_ms : int;
  cliff_max_ms : int;
  beach_quiet_ms : int;
  beach_max_ms : int;
  sandwich_bag_limit_ms : int;
  sandwich_tries : int;
  eat_quiet_ms : int;
  eat_max_ms : int;
  nemona_quiet_ms : int;
  nemona_max_ms : int;
  run_slot : int;
  flee_limit_ms : int;
  flee_settle_ms : int;
  realign_release_ms : int;
  beach_walk_limit_ms : int;
  houndoom_walk_limit_ms : int;
  escape_mash_limit_ms : int;
}

let timing =
  {
    poll_ms = 250;
    fall_wait_ms = 22_000;
    dialog_press_hold_ms = 100;
    dialog_press_wait_ms = 400;
    cliff_quiet_ms = 5_000;
    cliff_max_ms = 20_000;
    beach_quiet_ms = 8_000;
    beach_max_ms = 25_000;
    sandwich_bag_limit_ms = 30_000;
    sandwich_tries = 12;
    eat_quiet_ms = 25_000;
    eat_max_ms = 85_000;
    nemona_quiet_ms = 8_000;
    nemona_max_ms = 30_000;
    run_slot = 3;
    flee_limit_ms = 30_000;
    flee_settle_ms = 2_000;
    realign_release_ms = 1_000;
    beach_walk_limit_ms = 30_000;
    houndoom_walk_limit_ms = 60_000;
    escape_mash_limit_ms = 360_000;
  }

let press_a_fast steps =
  steps.submit
    [
      Wire.press ~hold_ms:timing.dialog_press_hold_ms
        ~cooldown_ms:timing.dialog_press_wait_ms [ Wire.A ];
    ]

let clear_dialog_quiet steps ~quiet_ms ~max_ms ~need_dialog =
  let start = steps.now () in
  let hard_deadline = start +. float_of_int max_ms in
  let rec go seen quiet_since =
    let t = steps.now () in
    let s = steps.read_screen () in
    if t >= hard_deadline then ()
    else if s.dialog <> No_dialog then (
      press_a_fast steps;
      go true (steps.now ()))
    else if
      ((not need_dialog) || seen) && t -. quiet_since >= float_of_int quiet_ms
    then ()
    else (
      Input.wait steps.submit timing.poll_ms;
      go seen quiet_since)
  in
  go false start

let story_screen s : Story_walk.screen =
  { dialog = s.dialog <> No_dialog; overworld = s.overworld }

let story_race steps cs ~stop =
  steps.race cs ~stop:(fun s -> stop (story_screen s))

let walk_steps steps : Story_walk.game_steps =
  {
    read_screen = (fun () -> story_screen (steps.read_screen ()));
    submit = steps.submit;
    now = steps.now;
    failed;
  }

let wait_for_bag steps =
  let deadline = steps.now () +. float_of_int timing.sandwich_bag_limit_ms in
  let rec go () =
    let s = steps.read_screen () in
    if s.bag <> Closed then Ok ()
    else if steps.now () >= deadline then
      Error (failed "bag_not_opened" "Bag did not open to feed Mom's Sandwich.")
    else (
      if s.dialog <> No_dialog then press_a_fast steps
      else Input.wait steps.submit timing.poll_ms;
      go ())
  in
  go ()

let select_sandwich steps =
  let rec go attempt =
    let s = steps.read_screen () in
    if s.bag = Row2_selected then Ok ()
    else if attempt >= timing.sandwich_tries then
      Error
        (failed "sandwich_not_selected" "Mom's Sandwich (row 2) not selected.")
    else (
      Input.press steps.submit Wire.Down;
      go (attempt + 1))
  in
  go 0

let feed_sandwich steps =
  log steps "waiting for Bag to feed Mom's Sandwich.";
  let* () = wait_for_bag steps in
  let* () = select_sandwich steps in
  log steps "feeding Mom's Sandwich.";
  Input.press steps.submit Wire.A;
  Input.press steps.submit Wire.A;
  clear_dialog_quiet steps ~quiet_ms:timing.eat_quiet_ms
    ~max_ms:timing.eat_max_ms ~need_dialog:true;
  Ok ()

let step_toward_run steps slot =
  if slot = timing.run_slot then Input.press steps.submit Wire.A
  else if slot = 0 then Input.press steps.submit Wire.Up
  else Input.press steps.submit Wire.Down

let rec flee_loop steps ~deadline ~saw_run =
  let s = steps.read_screen () in
  match s.battle_slot with
  | Some slot ->
      step_toward_run steps slot;
      flee_loop steps ~deadline ~saw_run:(saw_run || slot = timing.run_slot)
  | None when saw_run && s.dialog = No_dialog ->
      Input.wait steps.submit timing.flee_settle_ms;
      Ok ()
  | None when s.dialog <> No_dialog ->
      press_a_fast steps;
      flee_loop steps ~deadline ~saw_run
  | None when steps.now () >= deadline ->
      Error (failed "flee_failed" "could not flee cave battle.")
  | None ->
      Input.wait steps.submit timing.poll_ms;
      flee_loop steps ~deadline ~saw_run

let flee_if_in_battle steps =
  match (steps.read_screen ()).battle_slot with
  | None -> Ok ()
  | Some _ ->
      log steps "wild battle in cave; fleeing.";
      let deadline = steps.now () +. float_of_int timing.flee_limit_ms in
      flee_loop steps ~deadline ~saw_run:false

type cave_step =
  | Walk of { y : float; hold_ms : int; wait_ms : int }
  | Turn of { x : float; y : float; hold_ms : int }

(* Ported from PokemonSV_AutoStory_Segment_04.cpp lines 139..189. *)
let enter_cave_steps =
  [
    Walk { y = 1.0; hold_ms = 4800; wait_ms = 400 };
    Turn { x = 0.173; y = 0.844; hold_ms = 160 };
    Walk { y = 1.0; hold_ms = 8000; wait_ms = 400 };
    Turn { x = 0.252; y = 0.844; hold_ms = 160 };
  ]

let houndour_cave_steps =
  [
    Walk { y = 0.844; hold_ms = 3000; wait_ms = 160 };
    Turn { x = 0.803; y = 0.805; hold_ms = 240 };
    Walk { y = 1.0; hold_ms = 2000; wait_ms = 5000 };
    Turn { x = 0.173; y = 0.883; hold_ms = 240 };
    Walk { y = 0.844; hold_ms = 4000; wait_ms = 2000 };
    Turn { x = 0.646; y = 0.883; hold_ms = 240 };
    Walk { y = 0.844; hold_ms = 3000; wait_ms = 2000 };
    Walk { y = 0.844; hold_ms = 2000; wait_ms = 2000 };
    Walk { y = 0.844; hold_ms = 6000; wait_ms = 2000 };
    Turn { x = 0.567; y = 0.805; hold_ms = 160 };
    Walk { y = 0.844; hold_ms = 4000; wait_ms = 2000 };
    Walk { y = 0.844; hold_ms = 4000; wait_ms = 2000 };
    Turn { x = 0.646; y = 0.805; hold_ms = 200 };
    Walk { y = 0.844; hold_ms = 6000; wait_ms = 20000 };
  ]

let houndoom_approach_steps =
  [
    Walk { y = 0.844; hold_ms = 4000; wait_ms = 160 };
    Turn { x = 0.921; y = 0.844; hold_ms = 160 };
    Walk { y = 0.844; hold_ms = 2000; wait_ms = 160 };
    Turn { x = 1.0; y = 0.297; hold_ms = 160 };
    Walk { y = 0.844; hold_ms = 8000; wait_ms = 8000 };
  ]

let run_cave_step steps = function
  | Walk { y; hold_ms; wait_ms } ->
      let* () = flee_if_in_battle steps in
      Input.stick_with steps.submit (0., y) ~hold_ms ~release_ms:wait_ms;
      flee_if_in_battle steps
  | Turn { x; y; hold_ms } ->
      let* () = flee_if_in_battle steps in
      Input.stick_with steps.submit (x, y) ~hold_ms
        ~release_ms:timing.realign_release_ms;
      Input.press steps.submit Wire.L;
      flee_if_in_battle steps

let run_cave_steps steps list =
  List.fold_left
    (fun acc s ->
      let* () = acc in
      run_cave_step steps s)
    (Ok ()) list

let run steps =
  log steps "clearing cliff dialog and falling to the beach.";
  clear_dialog_quiet steps ~quiet_ms:timing.cliff_quiet_ms
    ~max_ms:timing.cliff_max_ms ~need_dialog:false;
  Input.wait steps.submit timing.fall_wait_ms;
  clear_dialog_quiet steps ~quiet_ms:timing.beach_quiet_ms
    ~max_ms:timing.beach_max_ms ~need_dialog:false;
  log steps "walking to Koraidon/Miraidon on the beach.";
  let* () =
    Story_walk.until_dialog ~race:(story_race steps) (walk_steps steps)
      Directional_spam_a ~limit_ms:timing.beach_walk_limit_ms
  in
  let* () = feed_sandwich steps in
  log steps "entering Inlet Grotto cave.";
  let* () = run_cave_steps steps enter_cave_steps in
  let* () =
    Story_walk.until_dialog ~race:(story_race steps) (walk_steps steps)
      Directional ~limit_ms:timing.houndoom_walk_limit_ms
  in
  clear_dialog_quiet steps ~quiet_ms:timing.nemona_quiet_ms
    ~max_ms:timing.nemona_max_ms ~need_dialog:false;
  log steps "rock break and Houndour wave.";
  let* () = run_cave_steps steps houndour_cave_steps in
  log steps "Houndoom encounter and cave escape.";
  let* () = run_cave_steps steps houndoom_approach_steps in
  Input.press steps.submit Wire.L;
  let* () =
    Story_walk.until_dialog ~race:(story_race steps) (walk_steps steps)
      Directional ~limit_ms:timing.houndoom_walk_limit_ms
  in
  Story_walk.mash_until_overworld ~b_after_a:false (walk_steps steps)
    ~limit_ms:timing.escape_mash_limit_ms
