(* Plan_file refuses a plan whose last event saves the game: the series runner
   saves after each pass (save-after-pass). A save mid-plan stays. *)

open OUnit2
open Matchers
open Frlg_checkpoints

let plan events =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "p", "title": "A plan", "events": [%s]},
       "execution": {"menu": "full"}}|}
    events

let save id =
  Printf.sprintf
    {|{"id": "%s", "kind": "game_action", "action": "save_game", "args": {}}|}
    id

let deposit =
  {|{"id": "deposit", "kind": "game_action", "action": "pc_deposit",
     "args": {"species": ["abra"]}}|}

let decoded events =
  Plan_file.decode ~source:"p" (Yojson.Safe.from_string (plan events))

let event_ids (p : Pokemon_engine.Plan.t) =
  Some
    (List.map (fun (e : Pokemon_engine.Plan.event) -> e.id) p.checkpoint.events)

let tests =
  [
    ( "a save last is refused, naming its event" >:: fun _ ->
      assert_that
        (decoded (deposit ^ ", " ^ save "save"))
        (is_error_and_holds
           (contains_substring "the last event \"save\" saves the game")) );
    ( "the refusal points at save-after-pass" >:: fun _ ->
      assert_that
        (decoded (deposit ^ ", " ^ save "save"))
        (is_error_and_holds (contains_substring "save-after-pass")) );
    ( "a save mid-plan stays" >:: fun _ ->
      assert_that
        (decoded (save "save_before" ^ ", " ^ deposit))
        (is_ok_and_holds
           (matching event_ids
              (elements_are
                 [
                   equal_to ~printer:Fun.id "save_before";
                   equal_to ~printer:Fun.id "deposit";
                 ]))) );
  ]

let () = run_test_tt_main ("plan_end_save" >::: tests)
