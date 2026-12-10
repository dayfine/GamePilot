(* Waterfall: the turn north it takes when the player faces another way, and
   the climb's result passed on. The fake game_steps records each call instead
   of pressing. *)

open OUnit2
open Matchers
open Frlg_actions
module D = Grid_geometry.Direction

type call = Turn of D.t | Climb

let recorded ?(climb = Ok ()) ~facing () =
  let calls = ref [] in
  let fake_game_steps =
    {
      Waterfall.turn = (fun d -> calls := Turn d :: !calls);
      climb =
        (fun () ->
          calls := Climb :: !calls;
          climb);
    }
  in
  let result = Waterfall.climb_falls fake_game_steps ~facing in
  (List.rev !calls, result)

let calls ~facing = fst (recorded ~facing ())

let code r =
  Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.code) r

let tests =
  [
    ( "facing the falls: the climb at once" >:: fun _ ->
      assert_that (calls ~facing:(Some D.North)) (equal_to [ Climb ]) );
    ( "facing along the water: a turn north first" >:: fun _ ->
      assert_that
        (calls ~facing:(Some D.East))
        (equal_to [ Turn D.North; Climb ]) );
    ( "facing unknown: a turn north first" >:: fun _ ->
      assert_that (calls ~facing:None) (equal_to [ Turn D.North; Climb ]) );
    ( "the climb ok is the action ok" >:: fun _ ->
      assert_that
        (code (snd (recorded ~facing:(Some D.North) ())))
        (equal_to (Ok ())) );
    ( "no question is the climb's failure" >:: fun _ ->
      let none = Pokemon_engine.Failure.cause "waterfall_no_prompt" "no box" in
      assert_that
        (code (snd (recorded ~climb:(Error none) ~facing:(Some D.North) ())))
        (equal_to (Error "waterfall_no_prompt")) );
  ]

let () = run_test_tt_main ("waterfall" >::: tests)
