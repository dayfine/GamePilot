(* Sv_actions.Battle_steps.use_move in a double: a move taken is not read as
   refused when the partner's action menu follows.

   Frames: the probe readings console A's daemon measured in Ryme's double
   (10.03, Violet, testing-18, 2026-12-10; fixtures/ryme-double-menus, taken
   from its wire log): the lead's action menu, its move menu on each slot, the
   target screen and the partner's action menu (two of them). The partner's
   menu, its cursor on Battle, reads as the move menu on slot 1 (and the
   action menu's reader reads nothing there); the run took it for a
   refusal three times (slot 0 after Terastallizing, then 1 and 3), took the
   lead's move back with B each time and failed with every slot refused.

   Fakes: [run_menus] handles [Effects] with the double's screens as a small
   state machine over those readings: A on the action menu opens the move
   menu, Down and Up move its cursor, A on a slot the game takes opens the
   target screen (a slot in [refuse] stays, one in [no_target], a move on
   both foes, shows the partner's menu at once), A there shows the partner's
   menu, and B on the partner's menu takes the lead's move back. *)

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
       "fixtures/ryme-double-menus.probes.jsonl")

let frame name : Effects.measurements =
  match List.assoc_opt name frames with
  | Some probes -> { seq = 1; t_ms = 0.; probes }
  | None -> { seq = 1; t_ms = 0.; probes = [] }

let first_button = function
  | [ Wire.Press { buttons = b :: _; _ } ] -> Some b
  | _ -> None

type outcome = { result : Pokemon_battle.Battle.move_result; taken_back : int }

let run_menus ?(refuse = []) ?(no_target = []) ?(terastallize = false) slot =
  let clock = ref 0. and state = ref `Action and cursor = ref 0 in
  let taken_back = ref 0 in
  let on_submit cmds =
    match (!state, first_button cmds) with
    | `Action, Some Wire.A ->
        cursor := 0;
        state := `Moves
    | `Moves, Some Wire.Down -> cursor := min 3 (!cursor + 1)
    | `Moves, Some Wire.Up -> cursor := max 0 (!cursor - 1)
    | `Moves, Some Wire.A when List.mem !cursor refuse -> ()
    | `Moves, Some Wire.A when List.mem !cursor no_target -> state := `Partner
    | `Moves, Some Wire.A -> state := `Target
    | `Moves, Some Wire.B -> state := `Action
    | `Target, Some Wire.A -> state := `Partner
    | `Partner, Some Wire.B ->
        incr taken_back;
        state := `Action
    | _ -> ()
  in
  let current () =
    match !state with
    | `Action -> frame "lead-action-menu"
    | `Moves -> frame (Printf.sprintf "move-menu-slot-%d" !cursor)
    | `Target -> frame "target-screen"
    | `Partner -> frame "partner-action-menu"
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
        let steps =
          Battle_steps.make ~terastallize ~double:true
            ~turn:(Double_turn.create ()) ~picture ~log:ignore ()
        in
        steps.use_move ~slot ~target:Default ~expect:None)
      () { effc }
  in
  { result; taken_back = !taken_back }

let show = function
  | Pokemon_battle.Battle.Chosen -> "chosen"
  | Refused -> "refused"
  | Blocked -> "blocked"
  | Other_move m -> "other " ^ m
  | Not_done why -> "not done: " ^ why

(* The readings behind the bug: the partner's menu reads as the move menu
   on slot 1 (and not as an action menu); only a real move menu shows PP
   digits on its pills. *)
let test_partner_menu_reads_as_moves _ =
  List.iter
    (fun name ->
      let m = frame name in
      assert_that (Sv_readers.Battle_menu.read m) is_none;
      assert_that
        (Sv_readers.Battle_move_menu.read m)
        (is_some_and (equal_to 1));
      assert_that (Sv_readers.Battle_move_menu.shown_with_pp m) is_none)
    [ "partner-action-menu"; "partner-action-menu-b" ];
  List.iter
    (fun slot ->
      assert_that
        (Sv_readers.Battle_move_menu.shown_with_pp
           (frame (Printf.sprintf "move-menu-slot-%d" slot)))
        (is_some_and (equal_to slot)))
    [ 0; 1; 2; 3 ]

let chosen ?no_target ?terastallize slot _ =
  let o = run_menus ?no_target ?terastallize slot in
  assert_that o.result (equal_to ~printer:show Pokemon_battle.Battle.Chosen);
  assert_that o.taken_back (equal_to ~printer:string_of_int 0)

let test_refused _ =
  let o = run_menus ~refuse:[ 0 ] 0 in
  assert_that o.result (equal_to ~printer:show Pokemon_battle.Battle.Refused)

let () =
  run_test_tt_main
    ("Sv_actions.Battle_steps.use_move (Ryme's double)"
    >::: [
           "the partner's menu reads as the move menu, without PP"
           >:: test_partner_menu_reads_as_moves;
           "slot 0 after Terastallizing is taken"
           >:: chosen ~terastallize:true 0;
           "slot 1 is taken" >:: chosen 1;
           "slot 3 is taken" >:: chosen 3;
           "slot 3 hitting both foes (no target screen) is taken"
           >:: chosen ~no_target:[ 3 ] 3;
           "a slot whose move menu stays up is refused" >:: test_refused;
         ])
