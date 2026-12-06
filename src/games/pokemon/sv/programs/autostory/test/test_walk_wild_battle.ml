(* Sv_autostory.Walk_wild_battle: a wild battle that interrupts a walk is fought by
   default (Fight, then the selected move), B on dialog, and fled after 3 turns
   not won; [Flee] runs at once.

   Fakes: [fake_game_steps] plays a scripted list of screens, one per command
   batch submitted (the last one stays), recording each button pressed ("wait"
   for a wait) and advancing a fake clock by each command's time. *)

open OUnit2
open Matchers
module WB = Sv_autostory.Walk_wild_battle

type frame = {
  overworld : bool;
  dialog : bool;
  battle : int option;
  move : int option;
}

let blank = { overworld = false; dialog = false; battle = None; move = None }
let menu slot = { blank with battle = Some slot }
let moves = { blank with move = Some 0 }
let dialog = { blank with dialog = true }
let overworld = { blank with overworld = true }

let fake_game_steps frames =
  let frames = ref frames in
  let pressed = ref [] in
  let lines = ref [] in
  let clock = ref 0. in
  let current () = List.hd !frames in
  let advance () =
    match !frames with _ :: (_ :: _ as rest) -> frames := rest | _ -> ()
  in
  let run = function
    | Wire.Wait { wait_ms } ->
        pressed := "wait" :: !pressed;
        clock := !clock +. float_of_int wait_ms
    | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
        List.iter
          (fun b -> pressed := Wire.string_of_button b :: !pressed)
          buttons;
        clock := !clock +. float_of_int (hold_ms + cooldown_ms)
  in
  let steps : WB.game_steps =
    {
      read_screen =
        (fun () ->
          let f = current () in
          { dialog = f.dialog; overworld = f.overworld });
      read_battle_slot = (fun () -> (current ()).battle);
      read_move_slot = (fun () -> (current ()).move);
      submit =
        (fun cs ->
          List.iter run cs;
          advance ());
      now = (fun () -> !clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
      log = (fun l -> lines := l :: !lines);
    }
  in
  (steps, (fun () -> List.rev !pressed), fun () -> List.rev !lines)

let check ?(choice = Sv_actions.Walk_wild_battle_choice.Fight) ?(ride = false)
    frames =
  let steps, pressed, lines = fake_game_steps frames in
  let res =
    WB.check_interrupt steps ~choice ~ride ~expect_talk:false ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, pressed (), lines ())

let battle_over = is_ok_and_holds (equal_to Sv_autostory.Map_walk.Battle_over)
let buttons = equal_to ~printer:(String.concat " ")
let first n l = List.filteri (fun i _ -> i < n) l
let after n l = List.filteri (fun i _ -> i >= n) l
let logged line lines = assert_that (List.mem line lines) (equal_to true)

let test_wins_in_one_turn _ =
  let res, pressed, lines =
    check [ menu 1; menu 0; moves; blank; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 5 pressed) (buttons [ "Up"; "A"; "A"; "wait"; "B" ]);
  logged "won wild battle in 1 turn(s); back in the overworld." lines

let test_evolution_after_win_gets_b _ =
  let evolving =
    { overworld = true; dialog = true; battle = None; move = None }
  in
  let res, pressed, _ =
    check
      [ menu 0; moves; dialog; overworld; evolving; blank; evolving; overworld ]
  in
  assert_that res battle_over;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "A"; "A"; "B"; "B"; "B"; "B" ])

let attack_turn = [ menu 0; moves; dialog ]

(* Fight, the first move, B on the dialog after it: one turn's presses. *)
let turn_presses = [ "A"; "A"; "B" ]
let turns n = List.concat (List.init n (fun _ -> turn_presses))
let three_turns = List.length (turns 3)

let test_flees_after_three_turns _ =
  let res, pressed, lines =
    check
      (attack_turn @ attack_turn @ attack_turn @ [ menu 0; menu 3; overworld ])
  in
  assert_that res battle_over;
  assert_that (first three_turns pressed) (buttons (turns 3));
  assert_that (after three_turns pressed) (buttons [ "Up"; "A" ]);
  logged "wild battle not won in 3 turns; fleeing." lines

let test_late_evolution_on_the_walk_gets_b _ =
  let evolving =
    { overworld = true; dialog = true; battle = None; move = None }
  in
  let res, pressed, _ = check [ evolving; evolving; overworld ] in
  assert_that res battle_over;
  assert_that
    (List.filter (fun b -> b <> "wait") pressed)
    (buttons [ "B"; "B" ])

let test_dialog_uses_b _ =
  (* After the attack: the faint text, the exp text, "learn a new move?" and
     its yes/no: B to each, never A. *)
  let res, pressed, _ =
    check [ menu 0; moves; dialog; dialog; dialog; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that (first 6 pressed) (buttons [ "A"; "A"; "B"; "B"; "B"; "B" ]);
  assert_that (List.mem "A" (after 2 pressed)) (equal_to false)

let test_flee_choice_runs_at_once _ =
  let res, pressed, _ = check ~choice:Flee [ menu 0; menu 3; overworld ] in
  assert_that res battle_over;
  assert_that pressed (buttons [ "Up"; "A" ])

let test_flee_after_fight_backs_out_of_move_menu _ =
  let res, pressed, _ =
    check
      (attack_turn @ attack_turn @ attack_turn
      @ [ menu 0; moves; menu 3; overworld ])
  in
  assert_that res battle_over;
  assert_that (first three_turns pressed) (buttons (turns 3));
  (* Up to Run on the move menu does nothing: B backs out, then A runs. *)
  assert_that (after three_turns pressed) (buttons [ "Up"; "B"; "A" ])

let test_call_is_gone_through_with_b _ =
  let res, pressed, lines =
    check ~ride:true (List.init 80 (fun _ -> dialog) @ [ overworld ])
  in
  assert_that res battle_over;
  assert_that
    (List.for_all (fun b -> b = "B" || b = "wait") pressed)
    (equal_to true);
  logged "a call interrupted the walk; going through it with B." lines

(* Charcadet's Fire Spin (02.21, 2026-12-06): every Run says "Can't escape!"
   and brings the menu back. The third return fights on with Tackle (move 2). *)
let trapped_flee =
  let move n = { blank with move = Some n } in
  [ menu 3; dialog; menu 3; dialog; menu 3; dialog; menu 3 ]
  @ [ menu 0; move 0; move 1; move 2; dialog; overworld ]

let flee frames = check ~choice:Sv_actions.Walk_wild_battle_choice.Flee frames

let test_trapped_flee_ends_the_battle _ =
  let res, _, _ = flee trapped_flee in
  assert_that res battle_over

(* Three Runs (A on Run, A on "Can't escape!"), then the fight. *)
let test_trapped_flee_runs_three_times _ =
  let _, pressed, _ = flee trapped_flee in
  assert_that
    (List.filteri (fun i _ -> i < 6) pressed)
    (buttons [ "A"; "A"; "A"; "A"; "A"; "A" ])

let test_trapped_flee_fights_with_tackle _ =
  let _, pressed, _ = flee trapped_flee in
  assert_that
    (List.filteri (fun i _ -> i >= 6) pressed)
    (buttons [ "Up"; "A"; "Down"; "Down"; "A"; "B" ])

let clear frames =
  let steps, pressed, _ = fake_game_steps frames in
  let res =
    WB.clear steps ~choice:Sv_actions.Walk_wild_battle_choice.Flee
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, pressed ())

let test_clear_ends_a_battle_that_blocks_the_save _ =
  let res, pressed = clear [ blank; menu 0; menu 3; overworld ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that pressed (buttons [ "B"; "Up"; "A" ])

let test_clear_with_no_battle_fails _ =
  let res, _ = clear [ overworld ] in
  assert_that res (is_error_and_holds (equal_to "no_wild_battle"))

let () =
  run_test_tt_main
    ("Sv_autostory.Walk_wild_battle"
    >::: [
           "one attack wins the battle" >:: test_wins_in_one_turn;
           "a dialog after the win (an evolution) gets B until quiet"
           >:: test_evolution_after_win_gets_b;
           "three turns not won fall back to fleeing"
           >:: test_flees_after_three_turns;
           "dialog after the attack gets B, never A" >:: test_dialog_uses_b;
           "a dialog over the overworld on the walk gets B"
           >:: test_late_evolution_on_the_walk_gets_b;
           "Flee runs at once" >:: test_flee_choice_runs_at_once;
           "a flee after a fight backs out of the move menu with B"
           >:: test_flee_after_fight_backs_out_of_move_menu;
           "clear ends a battle that blocks the save"
           >:: test_clear_ends_a_battle_that_blocks_the_save;
           "clear with no battle fails" >:: test_clear_with_no_battle_fails;
           "a call on a ride is gone through with B"
           >:: test_call_is_gone_through_with_b;
           "a trapped flee ends the battle"
           >:: test_trapped_flee_ends_the_battle;
           "a trapped flee runs three times"
           >:: test_trapped_flee_runs_three_times;
           "a trapped flee fights on with Tackle"
           >:: test_trapped_flee_fights_with_tackle;
         ])
