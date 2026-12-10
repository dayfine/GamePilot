(* Thin_ice_drop: its args, and the turns, steps and fall it takes. The fake
   game_steps records each call instead of pressing. *)

open OUnit2
open Matchers
open Frlg_actions
module D = Grid_geometry.Direction

type call = Turn of D.t | Step of D.t | Fall

let recorded ?(fall = Ok ()) ~facing direction =
  let calls = ref [] in
  let fake_game_steps =
    {
      Thin_ice_drop.turn = (fun d -> calls := Turn d :: !calls);
      step = (fun d -> calls := Step d :: !calls);
      wait_fall =
        (fun () ->
          calls := Fall :: !calls;
          fall);
    }
  in
  let result = Thin_ice_drop.drop fake_game_steps ~facing direction in
  (List.rev !calls, result)

let calls ~facing direction = fst (recorded ~facing direction)

let args json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let code r =
  Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.code) r

let tests =
  [
    ( "facing the ice: on, back, on again, then the fall" >:: fun _ ->
      assert_that
        (calls ~facing:(Some D.North) D.North)
        (equal_to
           [
             Step D.North;
             Turn D.South;
             Step D.South;
             Turn D.North;
             Step D.North;
             Fall;
           ]) );
    ( "facing away: a turn first" >:: fun _ ->
      assert_that
        (calls ~facing:(Some D.West) D.South)
        (equal_to
           [
             Turn D.South;
             Step D.South;
             Turn D.North;
             Step D.North;
             Turn D.South;
             Step D.South;
             Fall;
           ]) );
    ( "facing unknown: a turn first" >:: fun _ ->
      assert_that (List.hd (calls ~facing:None D.East)) (equal_to (Turn D.East))
    );
    ( "no fall is the fall's failure" >:: fun _ ->
      let no_fade = Pokemon_engine.Failure.cause "no_warp_fade" "no fade" in
      assert_that
        (code (snd (recorded ~fall:(Error no_fade) ~facing:None D.North)))
        (equal_to (Error "no_warp_fade")) );
    ( "direction" >:: fun _ ->
      assert_that
        (Thin_ice_drop.direction_of_args (args {|{"direction": "south"}|}))
        (equal_to (Ok D.South)) );
    ( "a bad direction is bad_args" >:: fun _ ->
      assert_that
        (code (Thin_ice_drop.direction_of_args (args {|{"direction": "up"}|})))
        (equal_to (Error "bad_args")) );
  ]

let () = run_test_tt_main ("thin_ice_drop" >::: tests)
