(* Battle_steps' use_move tells a move the game blocks for now (Taunt: its
   message with the arrow, then the move menu again, no turn) from a move
   used, on real mGBA frames (battle_look.mgba.probes.jsonl, as
   test_battle_look_frames.ml reads them). A fake handler shows the frames of
   a script in turn: an await holds on the first frame from the current one
   that its reader reads (the screen stays there), and times out at the last
   one; every press is recorded. *)

open OUnit2
open Matchers
open Frlg_battle

type move_result = Pokemon_battle.Battle.move_result =
  | Chosen
  | Refused
  | Blocked
  | Other_move of string
  | Not_done of string
[@@deriving show]

let frames =
  Image_probe_fixtures.read_image_probes "battle_look.mgba.probes.jsonl"

let frame name : Effects.measurements =
  match List.assoc_opt ("battle/" ^ name ^ ".png") frames with
  | Some probes -> { seq = 0; t_ms = 0.; probes }
  | None -> failwith ("no frame " ^ name)

let move_menu = frame "20261122-064507-08.01__move-menu"
let action_menu = frame "ekans-menu__action-menu"
let battle_text = frame "20261122-004503-01.05__battle-text"
let text_arrow = frame "ekans-opening__text-arrow"
let done_ : Wire.batch_done = { batch_id = "b"; seq = 0; t_ms = 0. }

let pressed (commands : Wire.command list) =
  List.concat_map
    (fun (c : Wire.command) ->
      match c with
      | Press { buttons; _ } -> List.map Wire.string_of_button buttons
      | _ -> [])
    commands

(* Runs [f] against the screens in turn; returns its result and the buttons
   pressed after the move's A. *)
let on_screens screens f =
  let shown = ref screens in
  let presses = ref [] in
  let rec await pred =
    match !shown with
    | [] -> Effects.Timeout
    | m :: rest ->
        if pred m then Effects.Holds m
        else if rest = [] then Effects.Timeout
        else (
          shown := rest;
          await pred)
  in
  let effc : type a. a Effect.t -> ((a, _) Effect.Deep.continuation -> _) option
      = function
    | Effects.Submit commands ->
        Some
          (fun k ->
            presses := !presses @ pressed commands;
            Effect.Deep.continue k done_)
    | Effects.Await (pred, _) ->
        Some (fun k -> Effect.Deep.continue k (await pred))
    | Effects.Read ->
        Some (fun k -> Effect.Deep.continue k (List.nth_opt !shown 0))
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k 0.)
    | _ -> None
  in
  let result = Effect.Deep.try_with f () { effc } in
  (result, !presses)

let use_move () =
  let steps = Battle_steps.make () in
  steps.use_move ~slot:0 ~target:Pokemon_battle.Battle.Default ~expect:None

let is_result = equal_to ~printer:show_move_result
let are_presses = equal_to ~printer:[%show: string list]

(* After A the last presses: B on the arrow, B from the move menu. *)
let last n l = List.filteri (fun i _ -> i >= List.length l - n) l

let test_taunt_blocks _ =
  let result, presses =
    on_screens
      [ move_menu; battle_text; text_arrow; move_menu; action_menu ]
      use_move
  in
  assert_that result (is_result ~msg:"the move menu came back" Blocked);
  assert_that (last 3 presses)
    (are_presses ~msg:"A, B on the arrow, B off the menu" [ "A"; "B"; "B" ])

let test_menu_back_without_arrow _ =
  let result, presses =
    on_screens [ move_menu; battle_text; move_menu; action_menu ] use_move
  in
  assert_that result (is_result ~msg:"the move menu came back" Blocked);
  assert_that (last 2 presses)
    (are_presses ~msg:"A, B off the menu" [ "A"; "B" ])

let test_move_used _ =
  let result, presses = on_screens [ move_menu; battle_text ] use_move in
  assert_that result (is_result ~msg:"no menu, no arrow: used" Chosen);
  assert_that (last 1 presses) (are_presses ~msg:"nothing after A" [ "A" ])

let test_arrow_then_turn _ =
  let result, presses =
    on_screens [ move_menu; text_arrow; battle_text ] use_move
  in
  assert_that result (is_result ~msg:"an arrow, no menu: used" Chosen);
  assert_that (last 2 presses)
    (are_presses ~msg:"A, B on the arrow" [ "A"; "B" ])

let () =
  run_test_tt_main
    ("move blocked"
    >::: [
           "taunt blocks" >:: test_taunt_blocks;
           "menu back without arrow" >:: test_menu_back_without_arrow;
           "move used" >:: test_move_used;
           "arrow then turn" >:: test_arrow_then_turn;
         ])
