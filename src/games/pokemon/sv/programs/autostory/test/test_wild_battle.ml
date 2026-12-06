(* Sv_autostory.Wild_battle: a wild battle that interrupts a walk is fought by
   default (Fight, then the selected move), B on dialog, and fled after 3 turns
   not won; [Flee] runs at once.

   Fakes: [fake_game_steps] plays a scripted list of screens, one per command
   batch submitted (the last one stays), recording each button pressed ("wait"
   for a wait) and advancing a fake clock by each command's time. *)

open OUnit2
open Matchers
module WB = Sv_autostory.Wild_battle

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

let check ?(choice = Sv_actions.Wild_battle_choice.Fight) frames =
  let steps, pressed, lines = fake_game_steps frames in
  let res =
    WB.check_interrupt steps ~choice ~ride:false ~expect_talk:false ()
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, pressed (), lines ())

let battle_over = is_ok_and_holds (equal_to Sv_autostory.Map_walk.Battle_over)
let buttons = equal_to ~printer:(String.concat " ")
let logged line lines = assert_that (List.mem line lines) (equal_to true)

let test_wins_in_one_turn _ =
  let res, pressed, lines =
    check [ menu 1; menu 0; moves; blank; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that pressed (buttons [ "Up"; "A"; "A"; "wait"; "B" ]);
  logged "won wild battle in 1 turn(s); back in the overworld." lines

let attack_turn = [ menu 0; moves; dialog ]

let test_flees_after_three_turns _ =
  let res, pressed, lines =
    check
      (attack_turn @ attack_turn @ attack_turn @ [ menu 0; menu 3; overworld ])
  in
  assert_that res battle_over;
  assert_that pressed
    (buttons [ "A"; "A"; "B"; "A"; "A"; "B"; "A"; "A"; "B"; "Up"; "A" ]);
  logged "wild battle not won in 3 turns; fleeing." lines

let test_dialog_uses_b _ =
  (* After the attack: the faint text, the exp text, "learn a new move?" and
     its yes/no: B to each, never A. *)
  let res, pressed, _ =
    check [ menu 0; moves; dialog; dialog; dialog; dialog; overworld ]
  in
  assert_that res battle_over;
  assert_that pressed (buttons [ "A"; "A"; "B"; "B"; "B"; "B" ])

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
  assert_that pressed
    (buttons [ "A"; "A"; "B"; "A"; "A"; "B"; "A"; "A"; "B"; "Up"; "B"; "A" ])

let () =
  run_test_tt_main
    ("Sv_autostory.Wild_battle"
    >::: [
           "one attack wins the battle" >:: test_wins_in_one_turn;
           "three turns not won fall back to fleeing"
           >:: test_flees_after_three_turns;
           "dialog after the attack gets B, never A" >:: test_dialog_uses_b;
           "Flee runs at once" >:: test_flee_choice_runs_at_once;
           "a flee after a fight backs out of the move menu with B"
           >:: test_flee_after_fight_backs_out_of_move_menu;
         ])
