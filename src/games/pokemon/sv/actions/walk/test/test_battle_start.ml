(* Sv_walk.Battle_start: a walk's "end": "battle" (the fork's
   overworld walk that stops at a battle): the route's interrupt check waits
   for the battle menu instead of fleeing, A on a dialog box on the way, and
   the walk after the route goes forward until the battle.

   Fakes: [fake_game_steps] plays a scripted list of screens, one per input
   sent (a press, a wait or a walk forward), on a clock that moves 250 ms per
   input (a walk forward: its whole limit when the overworld stays). *)

open OUnit2
open Matchers
module BS = Sv_walk.Battle_start

type frame = Overworld | Cutscene | Dialog | Battle_menu
type sent = { mutable inputs : int; mutable walks : int list }

let screen_of = function
  | Overworld -> { BS.dialog = false; overworld = true }
  | Cutscene | Battle_menu -> { BS.dialog = false; overworld = false }
  | Dialog -> { BS.dialog = true; overworld = false }

let input_ms = 250.

let fake_game_steps frames =
  let rest = ref frames and clock = ref 0. in
  let sent = { inputs = 0; walks = [] } in
  let current () = match !rest with [] -> Cutscene | f :: _ -> f in
  let advance ms =
    clock := !clock +. ms;
    match !rest with [] | [ _ ] -> () | _ :: more -> rest := more
  in
  let steps : BS.game_steps =
    {
      read_screen = (fun () -> screen_of (current ()));
      read_battle_slot =
        (fun () -> if current () = Battle_menu then Some 0 else None);
      walk_forward_until_overworld_gone =
        (fun ~limit_ms ->
          sent.walks <- limit_ms :: sent.walks;
          advance input_ms;
          if current () = Overworld then (
            clock := !clock +. float_of_int limit_ms;
            false)
          else true);
      submit =
        (fun _ ->
          sent.inputs <- sent.inputs + 1;
          advance input_ms);
      now = (fun () -> !clock);
      failed = (fun code text -> Engine_run.Failure.cause code text);
      log = ignore;
    }
  in
  (steps, sent)

let interrupt_printer = function
  | Sv_actions.Walk_interrupt.Continue -> "Continue"
  | Talk_started -> "Talk_started"
  | Battle_started -> "Battle_started"
  | Battle_over -> "Battle_over"

let fails_with code =
  is_error_and_holds
    (matching
       (fun (c : Engine_run.Failure.cause) -> Some c.code)
       (equal_to code))

let overworld_continues _ =
  let steps, sent = fake_game_steps [ Overworld ] in
  assert_that
    (BS.check_interrupt steps ())
    (is_ok_and_holds
       (equal_to ~printer:interrupt_printer Sv_actions.Walk_interrupt.Continue));
  assert_that sent.inputs (equal_to 0)

(* A cutscene, a line of dialog (one A), then the battle's menu: the route
   stops there, with nothing pressed toward Run. *)
let cutscene_dialog_battle _ =
  let steps, sent =
    fake_game_steps [ Cutscene; Dialog; Cutscene; Battle_menu ]
  in
  assert_that
    (BS.check_interrupt steps ())
    (is_ok_and_holds
       (equal_to ~printer:interrupt_printer
          Sv_actions.Walk_interrupt.Battle_started));
  assert_that sent.inputs (equal_to 3)

let dialog_back_to_overworld _ =
  let steps, _ = fake_game_steps [ Dialog; Overworld ] in
  assert_that
    (BS.check_interrupt steps ())
    (is_ok_and_holds
       (equal_to ~printer:interrupt_printer Sv_actions.Walk_interrupt.Continue))

let no_battle_within_wait _ =
  let steps, sent = fake_game_steps [ Cutscene ] in
  assert_that (BS.check_interrupt steps ()) (fails_with "battle_not_started");
  assert_that sent.inputs
    (equal_to (int_of_float (float_of_int BS.battle_wait_ms /. input_ms)))

let battle_already_up _ =
  let steps, sent = fake_game_steps [ Battle_menu ] in
  assert_that (BS.until_battle steps) (is_ok_and_holds (equal_to ()));
  assert_that (sent.inputs, sent.walks) (equal_to (0, []))

let walks_forward_into_battle _ =
  let steps, sent = fake_game_steps [ Overworld; Cutscene; Battle_menu ] in
  assert_that (BS.until_battle steps) (is_ok_and_holds (equal_to ()));
  assert_that sent.walks (equal_to [ BS.walk_limit_ms ])

let overworld_stays _ =
  let steps, sent = fake_game_steps [ Overworld ] in
  assert_that (BS.until_battle steps) (fails_with "battle_not_started");
  assert_that sent.walks (equal_to [ BS.walk_limit_ms ])

let () =
  run_test_tt_main
    ("Sv_walk.Battle_start"
    >::: [
           "the overworld: the route goes on" >:: overworld_continues;
           "a cutscene and a dialog, then the battle: the route stops"
           >:: cutscene_dialog_battle;
           "a dialog that closes back to the overworld: the route goes on"
           >:: dialog_back_to_overworld;
           "no battle menu within 60 s fails" >:: no_battle_within_wait;
           "after the route, a battle already up: nothing pressed"
           >:: battle_already_up;
           "after the route, forward until the battle"
           >:: walks_forward_into_battle;
           "after the route, 40 s forward with no battle fails"
           >:: overworld_stays;
         ])
