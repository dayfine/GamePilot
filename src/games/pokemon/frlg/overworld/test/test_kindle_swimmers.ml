(* Kindle Road's upper channel, Swimmer Maria (11, 32), who looks west and
   east, 4 tiles (console B, 10-rainbow-pass run 3, 2026-12-09): surfing
   "south 13" down column 8 from (8, 23), she saw the player on (8, 32), 9
   tiles in. Her "!", 2 tiles of walk-up and her text take 1.8s, longer than
   the 4 tiles left of the hold (0.5s, and 0.6s of watch), so her text showed after the hold, and the
   walk took it for one at the leg's end (8, 36), which she can't see: no
   trainer placed, the player 4 tiles behind the reckoning and the next legs
   astray. A text after a whole hold is timed from the hold's start like one
   in it.

   On the same column a Repel's end is a text no battle follows: the walk
   closes it and goes on. One fact a case. *)

open OUnit2
open Matchers
open Grid_geometry
open Grid_maps
open Frlg_overworld_fixtures
open Frlg_world
module S = Scripted_screen
module Route_target = Frlg_overworld.Route_target
module Route_walk = Frlg_overworld.Route_walk

let kindle = "OneIsland_KindleRoad"
let w = mgba_world [ kindle ]

type walked = {
  ended : (Connected_maps.place, string) result;
  fought : int;
  lines : string list;
}

(* A text [ms] into the first hold; B closes it onto [then_]. *)
let text_into ~ms ~then_ screen (p : S.press) =
  if S.holds_dpad p && p.index = 0 then
    S.show screen ~at_ms:(p.at_ms + ms) S.Dialog
  else if p.buttons = [ Wire.B ] && S.screen_at screen p.at_ms = S.Dialog then
    S.show screen ~at_ms:(p.at_ms + 1) then_

(* Surfing from (8, 23) south to (8, 36), a text [ms] into the hold. *)
let down_column_8 ~ms ~then_ =
  let log = ref [] and fought = ref 0 in
  let screen = S.create ~react:(text_into ~ms ~then_) () in
  let t : Route_walk.t =
    {
      world = w;
      gait = Running;
      flee = (fun () -> Ok ());
      fight_trainer =
        (fun () ->
          incr fought;
          S.show screen ~at_ms:screen.S.clock_ms S.Overworld;
          Ok ());
      watch_trainers = true;
      walked = Frlg_overworld.Walked_trail.create ();
      delays = Frlg_overworld.Walk_interrupts.delays ~console:false;
      log = (fun line -> log := line :: !log);
    }
  in
  let from = place w kindle 8 23 in
  let goal : Pokemon_engine.Pose.grid =
    { map = kindle; tiles = [ { x = 8; y = 36 } ]; facing = None }
  in
  let ended =
    match Route_target.plan w ~from ~facing:(Some Direction.South) goal with
    | Error e -> Error ("no plan: " ^ e)
    | Ok legs -> (
        match
          S.run screen (fun () ->
              Route_walk.walk t
                { place = from; facing = Some Direction.South }
                legs)
        with
        | Ok at -> Ok at.place
        | Error cause -> Error (Pokemon_engine.Failure.cause_to_string cause))
  in
  { ended; fought = !fought; lines = List.rev !log }

(* Maria's text due 3031 ms into the hold, after its 13 tiles. *)
let maria = lazy (down_column_8 ~ms:3000 ~then_:S.Battle)

(* A Repel's end 6 tiles into the hold, north of Maria's line. *)
let repel_ends = lazy (down_column_8 ~ms:950 ~then_:S.Overworld)

(* A Repel's end after the whole hold, when Maria's text is due. *)
let repel_ends_after = lazy (down_column_8 ~ms:3000 ~then_:S.Overworld)

let logged prefix lines walked =
  assert_that
    (List.filter (String.starts_with ~prefix) walked.lines)
    (elements_are (List.map (equal_to ~printer:Fun.id) lines))

let tests =
  [
    ( "the text after the hold places the player in Maria's west line"
    >:: fun _ ->
      logged "Route: a trainer's text"
        [
          "Route: a trainer's text 3000ms into the hold: stopped on (8, 32), 9 \
           of 13 tiles (text due 3031ms-3031ms).";
        ]
        (Lazy.force maria) );
    ( "Maria walks up beside the player" >:: fun _ ->
      logged "Route: the trainer stands"
        [ "Route: the trainer stands on (9, 32); on from (8, 32)." ]
        (Lazy.force maria) );
    ( "the walk goes on from (8, 32) to (8, 36)" >:: fun _ ->
      assert_that (Lazy.force maria).ended
        (is_ok_and_holds
           (equal_to ~printer:(place_text w) (place w kindle 8 36))) );
    ( "one battle" >:: fun _ ->
      assert_that (Lazy.force maria).fought (equal_to ~printer:string_of_int 1)
    );
    ( "a Repel's end is no trainer's battle" >:: fun _ ->
      assert_that (Lazy.force repel_ends).fought
        (equal_to ~printer:string_of_int 0) );
    ( "after a Repel's end the rest of the leg is held" >:: fun _ ->
      logged "Route: south"
        [ "Route: south 13, held whole."; "Route: south 7, held whole." ]
        (Lazy.force repel_ends) );
    ( "after a Repel's end the walk reaches (8, 36)" >:: fun _ ->
      assert_that (Lazy.force repel_ends).ended
        (is_ok_and_holds
           (equal_to ~printer:(place_text w) (place w kindle 8 36))) );
    ( "a Repel's end after the hold is no trainer's battle" >:: fun _ ->
      assert_that (Lazy.force repel_ends_after).fought
        (equal_to ~printer:string_of_int 0) );
    ( "a Repel's end after the hold leaves the player at (8, 36)" >:: fun _ ->
      assert_that (Lazy.force repel_ends_after).ended
        (is_ok_and_holds
           (equal_to ~printer:(place_text w) (place w kindle 8 36))) );
  ]

let () = run_test_tt_main ("kindle_swimmers" >::: tests)
