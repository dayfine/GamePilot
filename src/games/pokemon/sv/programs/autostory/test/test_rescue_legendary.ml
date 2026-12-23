(* Sv_autostory.Rescue_legendary: beach fall, Mom's Sandwich bag selection,
   Inlet Grotto cave steps with wild-battle flee recovery, and escape back to
   the overworld.

   Fakes: [fake_game_steps] replaces live probe reads, controller submits, and
   the wall clock with a stateful script driven by elapsed simulated time and
   the submitted button/stick commands. *)

open OUnit2
open Matchers
module RL = Sv_autostory.Rescue_legendary

let step_ms_of_cmd = function
  | Wire.Wait { wait_ms } -> wait_ms
  | Wire.Press { hold_ms; cooldown_ms; _ } -> hold_ms + cooldown_ms

let count_button btn cmds =
  List.fold_left
    (fun acc cmd ->
      match cmd with
      | Wire.Press { buttons; _ } when List.mem btn buttons -> acc + 1
      | _ -> acc)
    0 cmds

let is_forward_stick = function
  | Wire.Press { left_stick = Some _; hold_ms; _ } -> hold_ms >= 3000
  | _ -> false

let is_any_stick = function
  | Wire.Press { left_stick = Some _; _ } -> true
  | _ -> false

let has_button btn = function
  | Wire.Press { buttons; _ } -> List.mem btn buttons
  | Wire.Wait _ -> false

let fake_game_steps ~on_cmd ~read_screen =
  let clock = ref 0. in
  let cmds = ref [] in
  let send c =
    clock := !clock +. float_of_int (step_ms_of_cmd c);
    cmds := c :: !cmds;
    on_cmd c
  in
  let steps : RL.game_steps =
    {
      read_screen = (fun () -> read_screen !clock !cmds);
      submit = List.iter send;
      race =
        (fun batch ~stop ->
          List.exists
            (fun c ->
              send c;
              stop (read_screen !clock !cmds))
            batch);
      now = (fun () -> !clock);
      log = (fun _ -> ());
    }
  in
  (steps, cmds)

let test_happy_path _ =
  let phase = ref `Cliff in
  let saw_beach_dialog = ref false in
  let bag_downs = ref 0 in
  let cave_walks = ref 0 in
  let on_cmd cmd =
    if !phase = `Beach_walk && is_any_stick cmd then phase := `Beach_dialog
    else if !phase = `Beach_dialog && !saw_beach_dialog && has_button Wire.A cmd
    then phase := `Bag
    else if !phase = `Bag && has_button Wire.Down cmd then incr bag_downs
    else if !phase = `Bag && !bag_downs >= 2 && has_button Wire.A cmd then
      phase := `Eat_dialog
    else if !phase = `Eat_dialog && has_button Wire.A cmd then
      phase := `Cave_enter
    else if !phase = `Nemona_dialog && has_button Wire.A cmd then
      phase := `Cave_deep
    else if is_forward_stick cmd then (
      incr cave_walks;
      if !phase = `Cave_enter && !cave_walks >= 2 then phase := `Nemona_dialog
      else if !phase = `Cave_deep && !cave_walks >= 11 then
        phase := `Houndoom_dialog)
    else if !phase = `Houndoom_dialog && has_button Wire.A cmd then
      phase := `Overworld
  in
  let read_screen clock _ =
    match !phase with
    | `Cliff ->
        if clock >= 30_000. then phase := `Beach_walk;
        RL.nothing
    | `Beach_walk -> RL.nothing
    | `Beach_dialog ->
        saw_beach_dialog := true;
        { RL.nothing with dialog = Finished }
    | `Bag ->
        let bag : Sv_readers.Bag_menu.t =
          if !bag_downs >= 2 then Row2_selected else Open
        in
        { RL.nothing with bag }
    | `Eat_dialog -> { RL.nothing with dialog = Finished }
    | `Cave_enter -> RL.nothing
    | `Nemona_dialog -> { RL.nothing with dialog = Finished }
    | `Cave_deep -> RL.nothing
    | `Houndoom_dialog -> { RL.nothing with dialog = Finished }
    | `Overworld -> { RL.nothing with overworld = true }
  in
  let steps, cmds = fake_game_steps ~on_cmd ~read_screen in
  let result = RL.run steps in
  (match result with
  | Ok () -> ()
  | Error (c : Engine_run.Failure.cause) -> assert_failure c.code);
  assert_that (count_button Wire.Down !cmds) (equal_to 2)

let test_cave_flee_recovery _ =
  let phase = ref `Cliff in
  let saw_beach_dialog = ref false in
  let battle_state = ref `Pending in
  let bag_downs = ref 0 in
  let cave_walks = ref 0 in
  let on_cmd cmd =
    if !battle_state = `Slot0 && has_button Wire.Up cmd then
      battle_state := `Slot3
    else if !battle_state = `Slot3 && has_button Wire.A cmd then
      battle_state := `Cleared
    else if !phase = `Beach_walk && is_any_stick cmd then phase := `Beach_dialog
    else if !phase = `Beach_dialog && !saw_beach_dialog && has_button Wire.A cmd
    then phase := `Bag
    else if !phase = `Bag && has_button Wire.Down cmd then incr bag_downs
    else if !phase = `Bag && !bag_downs >= 1 && has_button Wire.A cmd then
      phase := `Eat_dialog
    else if !phase = `Eat_dialog && has_button Wire.A cmd then
      phase := `Cave_enter
    else if !phase = `Nemona_dialog && has_button Wire.A cmd then
      phase := `Cave_deep
    else if is_forward_stick cmd then (
      incr cave_walks;
      if !phase = `Cave_enter && !cave_walks >= 2 then phase := `Nemona_dialog
      else if !phase = `Cave_deep && !cave_walks = 5 then battle_state := `Slot0
      else if !phase = `Cave_deep && !cave_walks >= 11 then
        phase := `Houndoom_dialog)
    else if !phase = `Houndoom_dialog && has_button Wire.A cmd then
      phase := `Overworld
  in
  let read_screen clock _ =
    match !battle_state with
    | `Slot0 -> { RL.nothing with battle_slot = Some 0 }
    | `Slot3 -> { RL.nothing with battle_slot = Some 3 }
    | `Pending | `Cleared -> (
        match !phase with
        | `Cliff ->
            if clock >= 30_000. then phase := `Beach_walk;
            RL.nothing
        | `Beach_walk -> RL.nothing
        | `Beach_dialog ->
            saw_beach_dialog := true;
            { RL.nothing with dialog = Finished }
        | `Bag ->
            let bag : Sv_readers.Bag_menu.t =
              if !bag_downs >= 1 then Row2_selected else Open
            in
            { RL.nothing with bag }
        | `Eat_dialog -> { RL.nothing with dialog = Finished }
        | `Cave_enter -> RL.nothing
        | `Nemona_dialog -> { RL.nothing with dialog = Finished }
        | `Cave_deep -> RL.nothing
        | `Houndoom_dialog -> { RL.nothing with dialog = Finished }
        | `Overworld -> { RL.nothing with overworld = true })
  in
  let steps, cmds = fake_game_steps ~on_cmd ~read_screen in
  let result = RL.run steps in
  (match result with
  | Ok () -> ()
  | Error (c : Engine_run.Failure.cause) -> assert_failure c.code);
  assert_that !battle_state (equal_to `Cleared);
  assert_that (count_button Wire.Up !cmds) (equal_to 1);
  assert_that (count_button Wire.Down !cmds) (equal_to 1)

let test_bag_timeout _ =
  let beach_done = ref false in
  let on_cmd cmd = if is_any_stick cmd then beach_done := true in
  let read_screen _ _ =
    if !beach_done then RL.nothing else { RL.nothing with dialog = Finished }
  in
  let steps, _ = fake_game_steps ~on_cmd ~read_screen in
  assert_that (RL.run steps)
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "bag_not_opened")))

let test_sandwich_selection_failure _ =
  let phase = ref `Beach in
  let saw_dialog = ref false in
  let on_cmd cmd =
    if !phase = `Beach && is_any_stick cmd then phase := `Dialog
    else if !phase = `Dialog && !saw_dialog && has_button Wire.A cmd then
      phase := `Bag
  in
  let read_screen _ _ =
    match !phase with
    | `Beach -> RL.nothing
    | `Dialog ->
        saw_dialog := true;
        { RL.nothing with dialog = Finished }
    | `Bag -> { RL.nothing with bag = Open }
  in
  let steps, _ = fake_game_steps ~on_cmd ~read_screen in
  assert_that (RL.run steps)
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "sandwich_not_selected")))

let suite =
  "Rescue_legendary"
  >::: [
         "happy path" >:: test_happy_path;
         "cave battle flee recovery" >:: test_cave_flee_recovery;
         "bag timeout fails" >:: test_bag_timeout;
         "sandwich selection fails" >:: test_sandwich_selection_failure;
       ]

let () = run_test_tt_main suite
