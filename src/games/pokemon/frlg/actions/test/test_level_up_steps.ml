(* Level_up_steps and Battle_level_up_steps on synthetic probe frames:
   through_stats clears the stats box before returning, decline/leave_list use
   Level_up_screens.question (including evolution YES/NO without a battle text
   box), open_list advances quiet arrowless text, forget selects a row,
   leave_list retries a dropped B, stray menus dismiss with B, and evolution
   holds B when cancelled. A fake effect handler serves a scripted sequence of
   frames and timeouts while recording submitted button presses. *)

open OUnit2
open Matchers
open Frlg_actions

type who = Pokemon_battle.Level_up.who = Slot of int | Nickname of string
[@@deriving show]

type look = Pokemon_battle.Level_up.look =
  | Exp of who option
  | Stats of who option
  | Move_prompt
  | Forget_list
  | Evolving of who option
  | Back
  | Timed_out
[@@deriving show]

type scene = Pokemon_battle.Level_up.scene = Continues | Ended
[@@deriving show]

type step = Frame of Effects.measurements | Timeout_once

let solid id (r, g, b) =
  ( id,
    Wire.Color_stats { mean = { r; g; b }; stddev = { r = 0.; g = 0.; b = 0. } }
  )

let share id fraction = (id, Wire.Color_count { fraction; mean = None })
let frame probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }
let white = (250., 250., 250.)
let teal = (40., 81., 106.)
let gold = (200., 158., 47.)
let slate = (120., 115., 140.)
let tan = (180., 132., 80.)
let blank = frame []

let stats_box =
  frame
    [
      solid "battle.level_up.border_top" slate;
      solid "battle.level_up.border_right" slate;
      solid "battle.level_up.top" white;
      solid "battle.level_up.right" white;
    ]

let action_menu =
  frame
    [
      solid "battle.menu.top" white;
      solid "battle.menu.right" white;
      solid "battle.menu.box_top" teal;
      solid "battle.menu.box_right" teal;
    ]

let move_menu =
  frame
    [
      solid "battle.moves.top" white;
      solid "battle.moves.pp_top" white;
      solid "battle.moves.divider" (41., 49., 49.);
    ]

let battle_text =
  frame
    [
      solid "battle.box.top" teal;
      solid "battle.box.right" teal;
      solid "battle.box.line" white;
      solid "battle.box.gold" gold;
    ]

(* Evolution YES/NO box without battle_text_box: only Level_up_screens.question
   recognises it. *)
let yes_no_only =
  frame
    [
      solid "battle.yes_no.top" white;
      solid "battle.yes_no.right" white;
      solid "battle.yes_no.box_top" teal;
      solid "battle.yes_no.box_right" teal;
      share "battle.yes_no.frame" 0.5;
    ]

let forget_list row =
  frame
    [
      solid "summary.page1" tan;
      solid "summary.page2" tan;
      solid "summary.page3" white;
      share (Printf.sprintf "move_list.row%d" row) 0.8;
    ]

let done_ : Wire.batch_done = { batch_id = "b"; seq = 0; t_ms = 0. }

let recorded_presses (commands : Wire.command list) =
  List.concat_map
    (function
      | Wire.Press { buttons; hold_ms; _ } ->
          List.map (fun b -> (Wire.string_of_button b, hold_ms)) buttons
      | _ -> [])
    commands

let run_script first queue f =
  let current = ref first in
  let rest = ref queue in
  let now = ref 0. in
  let presses = ref [] in
  let rec await pred timeout_ms =
    if pred !current then Effects.Holds !current
    else
      match !rest with
      | [] ->
          now := !now +. float_of_int timeout_ms;
          Effects.Timeout
      | Timeout_once :: tl ->
          rest := tl;
          now := !now +. float_of_int timeout_ms;
          Effects.Timeout
      | Frame m :: tl ->
          current := m;
          rest := tl;
          await pred timeout_ms
  in
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Submit commands ->
        Some
          (fun k ->
            presses := !presses @ recorded_presses commands;
            (match !rest with
            | Frame m :: tl ->
                current := m;
                rest := tl
            | _ -> ());
            Effect.Deep.continue k done_)
    | Effects.Await (pred, timeout_ms) ->
        Some (fun k -> Effect.Deep.continue k (await pred timeout_ms))
    | Effects.Read -> Some (fun k -> Effect.Deep.continue k (Some !current))
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !now)
    | _ -> None
  in
  let result = Effect.Deep.try_with f () { effc } in
  (result, !presses)

let buttons presses = List.map fst presses
let is_look = equal_to ~printer:show_look
let is_scene = equal_to ~printer:show_scene
let are_buttons = equal_to ~printer:[%show: string list]

let test_through_stats_waits_for_clear _ =
  let steps = Battle_level_up_steps.make () in
  let (first, second), presses =
    run_script stats_box
      [ Frame stats_box; Frame stats_box; Frame stats_box; Frame action_menu ]
      (fun () ->
        let first = steps.next () in
        let second = steps.next () in
        (first, second))
  in
  assert_that first (is_look ~msg:"first next reports stats" (Stats None));
  assert_that second (is_look ~msg:"late stats frame cleared before next" Back);
  assert_that (buttons presses) (are_buttons [ "A"; "A"; "A" ])

let test_decline_and_leave_list_use_evolution_question _ =
  let steps = Battle_level_up_steps.make () in
  let declined, dec_presses =
    run_script yes_no_only
      [ Frame blank; Frame yes_no_only; Frame blank ]
      steps.decline
  in
  assert_that declined (equal_to ~printer:string_of_bool true);
  assert_that (buttons dec_presses) (are_buttons [ "B"; "A" ]);
  let left, leave_presses =
    run_script (forget_list 0)
      [
        Frame (forget_list 0);
        Timeout_once;
        Frame blank;
        Frame yes_no_only;
        Frame blank;
      ]
      steps.leave_list
  in
  assert_that left (equal_to ~printer:string_of_bool true);
  assert_that (buttons leave_presses) (are_buttons [ "B"; "B"; "A" ])

let test_open_list_and_forget _ =
  let steps = Battle_level_up_steps.make () in
  let opened, open_presses =
    run_script yes_no_only
      ((Frame battle_text :: List.init 7 (fun _ -> Timeout_once))
      @ [ Frame (forget_list 0) ])
      steps.open_list
  in
  assert_that opened (equal_to ~printer:string_of_bool true);
  assert_that (buttons open_presses) (are_buttons [ "A"; "A" ]);
  let forgot, forget_presses =
    run_script (forget_list 0)
      [ Frame (forget_list 2); Frame blank ]
      (fun () -> steps.forget 2)
  in
  assert_that forgot (equal_to ~printer:string_of_bool true);
  assert_that (buttons forget_presses) (are_buttons [ "Down"; "Down"; "A" ])

let test_evolution_and_stray_menu _ =
  let steps = Battle_level_up_steps.make () in
  let cancelled, cancel_presses =
    run_script battle_text [ Frame blank ] (fun () ->
        steps.evolution ~cancel:true)
  in
  assert_that cancelled (is_scene Ended);
  assert_that cancel_presses
    (equal_to ~printer:[%show: (string * int) list]
       [ ("B", Level_up_steps.evolution_hold_ms) ]);
  let continued, run_presses =
    run_script battle_text [ Frame yes_no_only ] (fun () ->
        steps.evolution ~cancel:false)
  in
  assert_that continued (is_scene Continues);
  assert_that (buttons run_presses) (are_buttons []);
  let after_stray, stray_presses =
    run_script move_menu [ Frame action_menu ] steps.next
  in
  assert_that after_stray (is_look Back);
  assert_that (buttons stray_presses) (are_buttons [ "B" ])

let () =
  run_test_tt_main
    ("level up steps"
    >::: [
           "through_stats waits for clear"
           >:: test_through_stats_waits_for_clear;
           "decline and leave_list use evolution question"
           >:: test_decline_and_leave_list_use_evolution_question;
           "open_list and forget" >:: test_open_list_and_forget;
           "evolution and stray menu" >:: test_evolution_and_stray_menu;
         ])
