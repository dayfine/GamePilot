(* Sv_actions.Remember_moves.run: a move into a free slot, a move over a named
   slot through the forget list, a move found by its type (one Down at a time),
   a named forget_slot unused on a free slot, and the failures (a row's icon of
   another type, four moves and no forget_slot, a learned slot showing another
   type, a type no row shows), each ending with the B back to the overworld.

   Fakes: [fake_game_steps] stands in for the Switch's screens: it records each
   step's call in order and answers with the icon colours given (the moves
   page's slots before and after, the remember list's row, the forget list's
   slot); [after_yes] holds one answer per remembered move, in turn, and
   [row_icons], when given, the remember list's rows in turn (then
   [row_icon]). *)

open OUnit2
open Matchers
module RM = Sv_actions.Remember_moves

let fire : Wire.rgb = { r = 245.; g = 40.; b = 40. }
let normal : Wire.rgb = { r = 164.; g = 165.; b = 165. }
let dark : Wire.rgb = { r = 80.; g = 70.; b = 70. }
let three_moves = [ Some fire; Some normal; Some normal; None ]
let four_moves = [ Some fire; Some normal; Some normal; Some fire ]

let fake_game_steps ?(row_icons = []) ~slots ~row_icon ~after_yes ~after_forget
    () =
  let calls = ref [] in
  let rows = ref row_icons in
  let next_row () =
    match !rows with
    | icon :: rest ->
        rows := rest;
        icon
    | [] -> row_icon
  in
  let call name = calls := name :: !calls in
  let answers = ref after_yes in
  let next_answer () =
    match !answers with
    | answer :: rest ->
        answers := rest;
        Ok answer
    | [] -> Error "no answer left"
  in
  let steps : RM.game_steps =
    {
      open_moves_page =
        (fun ~member ->
          call (Printf.sprintf "open member %d" member);
          Ok slots);
      open_remember_list = (fun () -> Ok (call "open remember list"));
      point_at_row =
        (fun ~row ->
          call (Printf.sprintf "row %d" row);
          Ok (next_row ()));
      remember =
        (fun () ->
          call "remember";
          next_answer ());
      point_at_slot =
        (fun ~slot ->
          call (Printf.sprintf "slot %d" slot);
          Ok (Some fire));
      forget =
        (fun () ->
          call "forget";
          Ok after_forget);
      leave = (fun () -> call "leave");
      log = ignore;
    }
  in
  (steps, calls)

let move ?forget_slot row : Sv_rules.Remember_move.t =
  { row = Some row; move_type = Fire; forget_slot }

let by_type ?forget_slot move_type : Sv_rules.Remember_move.t =
  { row = None; move_type; forget_slot }

let check ~steps ~calls ~moves ~result ~expected =
  assert_that
    (RM.run steps ~member:1 ~moves)
    (equal_to ~printer:[%show: (unit, string) result] result);
  assert_that (List.rev !calls)
    (equal_to ~printer:[%show: string list] expected)

let into_free_slot _ =
  let steps, calls =
    fake_game_steps ~slots:three_moves ~row_icon:(Some fire)
      ~after_yes:[ RM.Learned four_moves ] ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ move 0 ]
    ~result:(Ok ())
    ~expected:
      [ "open member 1"; "open remember list"; "row 0"; "remember"; "leave" ]

let over_a_slot _ =
  let replaced = [ Some fire; Some normal; Some normal; Some fire ] in
  let steps, calls =
    fake_game_steps
      ~slots:[ Some normal; Some normal; Some normal; Some fire ]
      ~row_icon:(Some fire) ~after_yes:[ RM.Asks_to_forget ]
      ~after_forget:replaced ()
  in
  check ~steps ~calls
    ~moves:[ move ~forget_slot:1 2 ]
    ~result:(Ok ())
    ~expected:
      [
        "open member 1";
        "open remember list";
        "row 2";
        "remember";
        "slot 1";
        "forget";
        "leave";
      ]

let other_type_on_row _ =
  let steps, calls =
    fake_game_steps ~slots:three_moves ~row_icon:(Some normal)
      ~after_yes:[ RM.Learned four_moves ] ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ move 1 ]
    ~result:
      (Error "SV remember_moves: row 1 shows an icon (164, 165, 165), not fire.")
    ~expected:[ "open member 1"; "open remember list"; "row 1"; "leave" ]

let four_moves_no_slot _ =
  let steps, calls =
    fake_game_steps ~slots:four_moves ~row_icon:(Some fire)
      ~after_yes:[ RM.Asks_to_forget ] ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ move 0 ]
    ~result:
      (Error
         "SV remember_moves: the member knows 4 moves: row 0 fire needs a \
          forget_slot.")
    ~expected:[ "open member 1"; "leave" ]

let free_slot_but_slot_named _ =
  let steps, calls =
    fake_game_steps ~slots:three_moves ~row_icon:(Some fire)
      ~after_yes:[ RM.Learned four_moves ] ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ move ~forget_slot:2 0 ]
    ~result:(Ok ())
    ~expected:
      [ "open member 1"; "open remember list"; "row 0"; "remember"; "leave" ]

let first_row_of_type _ =
  let steps, calls =
    fake_game_steps
      ~row_icons:[ Some normal; Some fire; Some normal ]
      ~slots:three_moves ~row_icon:(Some dark)
      ~after_yes:
        [ RM.Learned [ Some fire; Some normal; Some normal; Some dark ] ]
      ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ by_type Dark ]
    ~result:(Ok ())
    ~expected:
      [
        "open member 1";
        "open remember list";
        "row 0";
        "row 1";
        "row 1";
        "row 1";
        "remember";
        "leave";
      ]

(* Violet's lead in plan 02.33: four moves, so the dark row found by its icon
   goes over slot 2. *)
let first_row_of_type_over_a_slot _ =
  let steps, calls =
    fake_game_steps
      ~row_icons:[ Some normal; Some normal; Some fire; Some normal ]
      ~slots:four_moves ~row_icon:(Some dark) ~after_yes:[ RM.Asks_to_forget ]
      ~after_forget:[ Some fire; Some dark; Some normal; Some fire ]
      ()
  in
  check ~steps ~calls
    ~moves:[ by_type ~forget_slot:2 Dark ]
    ~result:(Ok ())
    ~expected:
      [
        "open member 1";
        "open remember list";
        "row 0";
        "row 1";
        "row 1";
        "row 1";
        "row 1";
        "remember";
        "slot 2";
        "forget";
        "leave";
      ]

let no_row_of_type _ =
  let steps, calls =
    fake_game_steps ~slots:three_moves ~row_icon:(Some normal)
      ~after_yes:[ RM.Learned four_moves ] ~after_forget:[] ()
  in
  assert_that
    (RM.run steps ~member:1 ~moves:[ by_type Dark ])
    (equal_to ~printer:[%show: (unit, string) result]
       (Error
          "SV remember_moves: no dark row in the remember list's first 40 rows."));
  assert_that (List.length !calls) (equal_to ~printer:string_of_int 43)

let learned_slot_other_type _ =
  let steps, calls =
    fake_game_steps ~slots:three_moves ~row_icon:(Some fire)
      ~after_yes:[ RM.Learned [ Some fire; Some normal; Some normal; None ] ]
      ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ move 0 ]
    ~result:(Error "SV remember_moves: move slot 4 shows no icon, not fire.")
    ~expected:
      [ "open member 1"; "open remember list"; "row 0"; "remember"; "leave" ]

let two_moves_in_turn _ =
  let steps, calls =
    fake_game_steps
      ~slots:[ Some normal; Some normal; None; None ]
      ~row_icon:(Some fire)
      ~after_yes:
        [
          RM.Learned [ Some normal; Some normal; Some fire; None ];
          RM.Learned [ Some normal; Some normal; Some fire; Some fire ];
        ]
      ~after_forget:[] ()
  in
  check ~steps ~calls
    ~moves:[ move 0; move 3 ]
    ~result:(Ok ())
    ~expected:
      [
        "open member 1";
        "open remember list";
        "row 0";
        "remember";
        "open remember list";
        "row 3";
        "remember";
        "leave";
      ]

let () =
  run_test_tt_main
    ("Sv_actions.Remember_moves"
    >::: [
           "a free slot: the move goes last" >:: into_free_slot;
           "four moves: the forget list, the named slot replaced"
           >:: over_a_slot;
           "a row of another type is not picked" >:: other_type_on_row;
           "four moves and no forget_slot: nothing opened"
           >:: four_moves_no_slot;
           "a free slot and a forget_slot named: the free slot taken"
           >:: free_slot_but_slot_named;
           "no row: Down one at a time to the first row of the type"
           >:: first_row_of_type;
           "no row, four moves: the type's row over the named slot"
           >:: first_row_of_type_over_a_slot;
           "no row of the type in the scan fails" >:: no_row_of_type;
           "a learned slot of another type fails" >:: learned_slot_other_type;
           "two moves in turn, each from the moves page" >:: two_moves_in_turn;
         ])
