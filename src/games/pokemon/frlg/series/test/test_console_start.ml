(* Console_start and Last_end: a console run starts from the end carried in
   the series, the start its kept frame proved, or the console's last saved
   end; with none it is unknown, never the declared start. The last end
   round-trips through a states folder that did not exist. Runs in a
   temporary folder. *)

open OUnit2
open Matchers
open Frlg_series
module Pose = Pokemon_engine.Pose

let tile x y : Grid_geometry.Tile_pos.t = { x; y }

let at map x y : Pose.observed =
  { at_map = map; at_tile = tile x y; faces = Some South }

let five_island : Pose.t =
  Grid { map = "FiveIsland"; tiles = [ tile 8 10 ]; facing = Some West }

let celadon = at "CeladonCity" 39 21
let printer = Option.fold ~none:"unknown" ~some:Pose.observed_to_string
let route_7 = at "Route7" 13 5
let at_place = equal_to ~printer:Pose.observed_to_string

let switch_on serial =
  Live_run.Daemon_process.Switch
    { serial; frames = Capture { device = "0"; fourcc = None } }

let switch = switch_on (Some "/dev/cu.board")
let dry_run = switch_on None
let mgba = Live_run.Daemon_process.Mgba { port = 0 }

(* The last end after a pass ended at [at], Celadon City before it. *)
let after_pass (backend, at) =
  let states = Filename.temp_dir "last_end_" "" in
  let console_id = Some "console-b" in
  Result.bind (Last_end.write ~states ~console_id (Some celadon)) (fun () ->
      Last_end.after_pass ~states ~console_id ~log:ignore backend at;
      Last_end.load ~states ~console_id)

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
    ( "an end's frame is the next start's only when the next starts there"
    >:: fun _ ->
      let vermilion : Pose.grid =
        { map = "VermilionCity"; tiles = [ tile 15 7 ]; facing = Some South }
      in
      let gate : Pose.grid =
        {
          map = "FuchsiaCity_SafariZone_Entrance";
          tiles = [ tile 4 4 ];
          facing = Some North;
        }
      in
      let kept end_at next = Console_start.next_starts_at_end ~end_at next in
      assert_equal [ false; true; true ]
        [
          (* Console B, 2026-12-21: 139c's end at Vermilion was kept as the
             start of 139d, in the Safari gate. *)
          kept (Some vermilion) (Some (Grid gate));
          kept (Some gate) (Some (Grid gate));
          kept (Some vermilion) None;
        ] );
    ( "the last end round-trips, the states folder made" >:: fun _ ->
      let states =
        Filename.concat (Filename.temp_dir "last_end_" "") "missing/states"
      in
      let console_id = Some "console-b" in
      assert_equal (Ok None) (Last_end.load ~states ~console_id);
      assert_equal (Ok ()) (Last_end.write ~states ~console_id (Some celadon));
      assert_equal (Ok (Some celadon)) (Last_end.load ~states ~console_id) );
    ( "a pass's end replaces the last end on the Switch, an unknown one too"
    >:: fun _ ->
      assert_that
        (List.map after_pass [ (switch, Some route_7); (switch, None) ])
        (elements_are
           [
             is_ok_and_holds (is_some_and (at_place route_7));
             is_ok_and_holds is_none;
           ]) );
    ( "a pass in a dry run or on mGBA leaves the last end" >:: fun _ ->
      assert_that
        (List.map after_pass [ (dry_run, None); (mgba, None) ])
        (each (is_ok_and_holds (is_some_and (at_place celadon)))) );
    ( "the last pass's end is carried, not an earlier pass's" >:: fun _ ->
      let passed at =
        ((), Live_checkpoint.Passed { goal = None; at; nothing_left = false })
      in
      let failed =
        ((), Live_checkpoint.Failed { at = "x"; reason = "x"; repeats = false })
      in
      assert_that
        (Live_checkpoint.last_passing_end
           [ passed (Some celadon); passed (Some route_7); failed ])
        (is_some_and (at_place route_7));
      assert_that
        (Live_checkpoint.last_passing_end
           [ passed (Some celadon); passed None ])
        is_none );
  ]

let () = run_test_tt_main ("console_start" >::: tests)
