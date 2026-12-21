(* Console_start and Last_end: a console run starts from the end carried in
   the series, the start its kept frame proved, or the console's last saved
   end; with none it is unknown, never the declared start. The last end
   round-trips through a states folder that did not exist. Runs in a
   temporary folder. *)

open OUnit2
open Frlg_series
module Pose = Pokemon_engine.Pose

let tile x y : Grid_geometry.Tile_pos.t = { x; y }

let at map x y : Pose.observed =
  { at_map = map; at_tile = tile x y; faces = Some South }

let five_island : Pose.t =
  Grid { map = "FiveIsland"; tiles = [ tile 8 10 ]; facing = Some West }

let celadon = at "CeladonCity" 39 21
let printer = Option.fold ~none:"unknown" ~some:Pose.observed_to_string
let position_is expected actual = assert_equal ~printer expected actual

let tests =
  [
    ( "a last end in another region is where the run starts" >:: fun _ ->
      position_is (Some celadon)
        (Console_start.position ~carried:None ~proven:false
           ~last_end:(Some celadon)) );
    ( "no carried end, no proof, no last end: unknown, not the start"
    >:: fun _ ->
      position_is None
        (Console_start.position ~carried:None ~proven:false ~last_end:None) );
    ( "a frame that proved the start beats the last end" >:: fun _ ->
      position_is None
        (Console_start.position ~carried:None ~proven:true
           ~last_end:(Some celadon)) );
    ( "the end carried in the series beats the rest" >:: fun _ ->
      let carried = Some (at "FiveIsland" 8 10) in
      position_is carried
        (Console_start.position ~carried ~proven:true ~last_end:(Some celadon))
    );
    ( "a start frame is kept only when the player is known at the start"
    >:: fun _ ->
      let keep carried last_end =
        Console_start.keep_frames ~carried ~last_end (Some five_island)
      in
      assert_equal
        [ false; false; true; true ]
        [
          keep None None;
          keep None (Some celadon);
          keep None (Some (at "FiveIsland" 8 10));
          keep (Some (at "FiveIsland" 8 10)) (Some celadon);
        ] );
    ( "the last end round-trips, the states folder made" >:: fun _ ->
      let states =
        Filename.concat (Filename.temp_dir "last_end_" "") "missing/states"
      in
      let console_id = Some "console-b" in
      assert_equal (Ok None) (Last_end.load ~states ~console_id);
      assert_equal (Ok ()) (Last_end.write ~states ~console_id celadon);
      assert_equal (Ok (Some celadon)) (Last_end.load ~states ~console_id) );
  ]

let () = run_test_tt_main ("console_start" >::: tests)
