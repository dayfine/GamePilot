(* Sv_actions.Battle_steps.use_move in a single: a move menu already open when
   the move is chosen (a stray A opened it) is used as it is.

   Frames: the probe readings console A's daemon measured in Grusha's battle
   (11.04 testing-2, Violet, English, 2026-12-11; fixtures/grusha-single-menus,
   taken from its wire log, each probe's last reading carried forward since a
   frame sends only what changed): the action menu, the move menu on slot 0
   and the turn playing. The intro's last A landed as the action menu faded
   in: the action menu read for four frames (about 110 ms), then the move menu
   opened. The run pressed A again for the move menu, which chose Torch Song
   without Terastallizing, and failed waiting for a move menu that had come
   and gone.

   Fakes: [run_menus] handles [Effects] with the battle's screens as a small
   state machine over those readings: A on the action menu opens the move
   menu, B there goes back to it, A on the move menu plays the turn; it
   records the buttons pressed. *)

open OUnit2
open Matchers
open Sv_actions

let frames =
  List.map
    (fun (path, probes) ->
      let name = Filename.basename path in
      let cut = String.rindex name '-' in
      (String.sub name 0 cut, probes))
    (Image_probe_fixtures.read_image_probes
       "fixtures/grusha-single-menus.probes.jsonl")

let frame name : Effects.measurements =
  match List.assoc_opt name frames with
  | Some probes -> { seq = 1; t_ms = 0.; probes }
  | None -> { seq = 1; t_ms = 0.; probes = [] }

let first_button = function
  | [ Wire.Press { buttons = b :: _; _ } ] -> Some b
  | _ -> None

type outcome = {
  result : Pokemon_battle.Battle.move_result;
  pressed : Wire.button list;
}

let run_menus ~start ~terastallize =
  let clock = ref 0. and state = ref start in
  let pressed = ref [] in
  let on_submit cmds =
    Option.iter (fun b -> pressed := b :: !pressed) (first_button cmds);
    match (!state, first_button cmds) with
    | `Action, Some Wire.A -> state := `Moves
    | `Moves, Some Wire.A -> state := `Playing
    | `Moves, Some Wire.B -> state := `Action
    | _ -> ()
  in
  let current () =
    match !state with
    | `Action -> frame "action-menu"
    | `Moves -> frame "move-menu-slot-0"
    | `Playing -> frame "turn-playing"
  in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option = function
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !clock)
    | Effects.Subscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Unsubscribe _ -> Some (fun k -> Effect.Deep.continue k [])
    | Effects.Submit cmds ->
        Some
          (fun k ->
            clock := !clock +. 100.;
            on_submit cmds;
            Effect.Deep.continue k
              { Wire.batch_id = "1"; seq = 1; t_ms = !clock })
    | Effects.Read ->
        Some
          (fun k ->
            clock := !clock +. 10.;
            Effect.Deep.continue k (Some (current ())))
    | Effects.Await (pred, _) ->
        Some
          (fun k ->
            let m = current () in
            Effect.Deep.continue k
              (if pred m then Effects.Holds m else Effects.Timeout))
    | _ -> None
  in
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  let result =
    Effect.Deep.try_with
      (fun () ->
        let steps = Battle_steps.make ~terastallize ~picture ~log:ignore () in
        steps.use_move ~slot:0 ~target:Default ~expect:None)
      () { effc }
  in
  { result; pressed = List.rev !pressed }

let show = function
  | Pokemon_battle.Battle.Chosen -> "chosen"
  | Refused -> "refused"
  | Blocked -> "blocked"
  | Other_move m -> "other " ^ m
  | Not_done why -> "not done: " ^ why

let show_buttons bs = String.concat " " (List.map Wire.string_of_button bs)

(* The readings: the action menu reads on Battle and is no move menu; the
   move menu reads on slot 0 with its PP digits; the turn reads as neither. *)
let test_readings _ =
  let action = frame "action-menu" and moves = frame "move-menu-slot-0" in
  let playing = frame "turn-playing" in
  assert_that (Sv_readers.Battle_menu.read action) (is_some_and (equal_to 0));
  assert_that (Sv_readers.Battle_move_menu.shown_with_pp action) is_none;
  assert_that (Sv_readers.Battle_menu.read moves) is_none;
  assert_that
    (Sv_readers.Battle_move_menu.shown_with_pp moves)
    (is_some_and (equal_to 0));
  assert_that (Sv_readers.Battle_menu.read playing) is_none;
  assert_that (Sv_readers.Battle_move_menu.read playing) is_none

(* Terastallizes (R) then takes slot 0 (A), whichever menu it starts on; the B
   after is the single's refusal check. *)
let chosen_with_tera start want _ =
  let o = run_menus ~start ~terastallize:true in
  assert_that o.result (equal_to ~printer:show Pokemon_battle.Battle.Chosen);
  assert_that o.pressed (equal_to ~printer:show_buttons want)

let () =
  run_test_tt_main
    ("Sv_actions.Battle_steps.use_move (Grusha's single)"
    >::: [
           "the action menu, move menu and turn read apart" >:: test_readings;
           "from the action menu: A, then R and A on the move"
           >:: chosen_with_tera `Action Wire.[ A; R; A; B ];
           "a move menu already open: R and A on the move, no A before"
           >:: chosen_with_tera `Moves Wire.[ R; A; B ];
         ])
