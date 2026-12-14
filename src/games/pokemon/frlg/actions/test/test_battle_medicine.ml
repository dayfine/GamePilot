(* Unit tests for Frlg_actions.Battle_medicine.use on fake game_steps: a repeat
   use finds the medicine under the pocket's kept cursor and goes straight to
   USE; another row searches the pocket from its top. *)

open Frlg_actions
module BM = Battle_medicine

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_eq label actual expected =
  if actual <> expected then fail (label ^ ": mismatch")

(* The cursor reads [cursor] each time; the search finds [found]. Every step
   is recorded by name. *)
let fake_game_steps ~cursor ~found =
  let calls = ref [] in
  let call name = calls := name :: !calls in
  let steps : BM.game_steps =
    {
      open_items = (fun () -> call "open_items");
      read_cursor =
        (fun _ ->
          call "read_cursor";
          cursor);
      search =
        (fun _ ->
          call "search";
          found);
      close_bag = (fun () -> call "close_bag");
      use_at_cursor = (fun ~row:_ _ -> call "use_at_cursor");
      use_found = (fun ~row:_ _ -> call "use_found");
    }
  in
  (steps, fun () -> List.rev !calls)

(* Console B, 2026-12-10 (shiny Ho-Oh): the second Full Restore of a battle
   searched the pocket again; the cursor is still on it, so it goes straight. *)
let test_repeat_use_goes_straight () =
  let steps, calls =
    fake_game_steps ~cursor:(BM.Under_cursor { held = Some 24 }) ~found:None
  in
  assert_eq "under the cursor: used"
    (BM.use steps ~log:ignore "full-restore")
    (BM.Used { held = Some 24 });
  assert_eq "under the cursor: no search" (calls ())
    [ "open_items"; "read_cursor"; "use_at_cursor" ]

(* The last Full Restore used, the list closed up: the cursor's row reads
   another item, and the pocket is searched. *)
let test_mismatch_searches () =
  let steps, calls = fake_game_steps ~cursor:BM.Elsewhere ~found:(Some 5) in
  assert_eq "elsewhere: used"
    (BM.use steps ~log:ignore "max-potion")
    (BM.Used { held = Some 5 });
  assert_eq "elsewhere: searched, then used" (calls ())
    [ "open_items"; "read_cursor"; "search"; "use_found" ]

let test_none_held_closes () =
  let steps, calls = fake_game_steps ~cursor:BM.Elsewhere ~found:(Some 0) in
  assert_eq "none held" (BM.use steps ~log:ignore "full-restore") BM.Not_held;
  assert_eq "none held: the bag closed" (calls ())
    [ "open_items"; "read_cursor"; "search"; "close_bag" ]

let () =
  test_repeat_use_goes_straight ();
  test_mismatch_searches ();
  test_none_held_closes ();
  print_endline "OK"
