(* Sv_actions.Battle_level_up_steps under Pokemon_battle.Level_up: a scene let
   run with A, a cancelled one held with B, a move declined with B and a
   second Yes/No ("give up on learning?") answered with A; an evolution's
   "Forget a move" / "Keep current moves" choice declined with Down and A on
   "Keep current moves", and a list to forget from that showed all the same
   left by choosing its last row, the move offered.

   Fakes: [run] plays a scripted list of screens, one per command batch
   submitted (the last one stays), recording each button pressed and advancing
   a fake clock by each command's time, and returns Level_up's outcomes with
   the buttons. *)

open OUnit2
open Matchers
module L = Pokemon_battle.Level_up
module P = Pokemon_battle.Level_up_policy
module Steps = Sv_actions.Battle_level_up_steps

let screen ?(scene = Sv_readers.Evolution_scene.Not_shown) ?(dialog = false)
    ?(yes_no = false) ?(choice = Sv_readers.Move_learn_choice.Not_shown)
    ?forget_cursor () : Steps.screen =
  {
    scene;
    dialog = (if dialog then Finished else No_dialog);
    yes_no;
    choice;
    forget_cursor;
  }

let before = screen ~scene:Before ()
let lit = screen ~scene:Lit ()
let gone = screen ()
let prompt = screen ~dialog:true ~yes_no:true ()
let on_forget = screen ~dialog:true ~choice:On_forget ()
let on_keep = screen ~dialog:true ~choice:On_keep ()
let forget_list row = screen ~forget_cursor:row ()

let run ?(policy = Steps.policy) frames =
  let frames = ref frames and pressed = ref [] and clock = ref 0. in
  let advance () =
    match !frames with _ :: (_ :: _ as rest) -> frames := rest | _ -> ()
  in
  let one = function
    | Wire.Wait { wait_ms } -> clock := !clock +. float_of_int wait_ms
    | Wire.Press { buttons; hold_ms; cooldown_ms; _ } ->
        List.iter
          (fun b -> pressed := Wire.string_of_button b :: !pressed)
          buttons;
        clock := !clock +. float_of_int (hold_ms + cooldown_ms)
  in
  let steps =
    Steps.make
      ~read_screen:(fun () -> List.hd !frames)
      ~submit:(fun cs ->
        List.iter one cs;
        advance ())
      ~now:(fun () -> !clock)
      ~log:ignore
  in
  let outcomes = L.run steps policy ~members:Steps.party in
  (outcomes, List.rev !pressed)

(* Slot 1's outcome, the one member the scripts' screens go to. *)
let slot_1 = function
  | Ok (o :: _ : L.outcome list) -> o
  | Ok [] -> assert_failure "no outcome"
  | Error why -> assert_failure ("failed: " ^ why)

let evolution = equal_to ~printer:L.evolution_name
let buttons = equal_to ~printer:(String.concat " ")

let test_scene_runs_with_a _ =
  let result, pressed = run [ before; before; lit; gone ] in
  assert_that (slot_1 result).evolution (evolution L.Evolved);
  assert_that pressed (buttons [ "A"; "A"; "A" ])

let test_cancel_holds_b _ =
  let policy = P.for_everyone P.decline_all in
  let result, pressed = run ~policy [ before; before; gone ] in
  assert_that (slot_1 result).evolution (evolution L.Cancelled);
  assert_that pressed (buttons [ "B"; "B" ])

let test_move_declined _ =
  let result, pressed = run [ prompt; gone ] in
  assert_that (slot_1 result).declined (size_is 1);
  assert_that pressed (buttons [ "B" ])

let test_second_yes_no_confirmed _ =
  let _, pressed = run [ prompt; gone; prompt; gone ] in
  assert_that pressed (buttons [ "B"; "A" ])

let test_move_after_the_scene_declined _ =
  let result, pressed = run [ before; lit; prompt; lit; gone ] in
  assert_that (slot_1 result).evolution (evolution L.Evolved);
  assert_that (slot_1 result).declined (size_is 1);
  assert_that pressed (buttons [ "A"; "A"; "B" ])

(* The choice read: Down onto "Keep current moves", then A on it. *)
let test_choice_keeps_moves _ =
  let result, pressed = run [ on_forget; on_keep; gone ] in
  assert_that (slot_1 result).declined (size_is 1);
  assert_that pressed (buttons [ "Down"; "A" ])

(* The list after an A took "Forget a move": Down to row 4, the move offered,
   A on it, A on the question after; the member keeps its four. *)
let test_list_left_by_the_offered_move _ =
  let result, pressed =
    run
      [
        forget_list 0;
        forget_list 1;
        forget_list 2;
        forget_list 3;
        forget_list 4;
        screen ~dialog:true ~yes_no:true ~forget_cursor:4 ();
        gone;
      ]
  in
  assert_that (slot_1 result).declined (size_is 1);
  assert_that (slot_1 result).learned is_empty;
  assert_that pressed (buttons [ "Down"; "Down"; "Down"; "Down"; "A"; "A" ])

let test_nothing_shows_back _ =
  let result, pressed = run [ gone ] in
  assert_that (slot_1 result).evolution (evolution L.No_evolution);
  assert_that (slot_1 result).declined is_empty;
  assert_that pressed (buttons [])

let () =
  run_test_tt_main
    ("Sv_actions.Battle_level_up_steps"
    >::: [
           "a scene runs with A, never B" >:: test_scene_runs_with_a;
           "a cancelled scene gets B" >:: test_cancel_holds_b;
           "a move to learn is declined with B" >:: test_move_declined;
           "a second Yes/No after the decline gets A"
           >:: test_second_yes_no_confirmed;
           "a move after the scene is declined, the scene let run"
           >:: test_move_after_the_scene_declined;
           "the evolution's choice: Keep current moves"
           >:: test_choice_keeps_moves;
           "a list to forget from: the move offered chosen"
           >:: test_list_left_by_the_offered_move;
           "no scene and no Yes/No: back at once" >:: test_nothing_shows_back;
         ])
