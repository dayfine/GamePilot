(* Walked_tiles.tiles_walked on made-up shots: a textured map scrolled k tiles
   reads k; a still map 0; a person walking near the edge does not change the
   count; a screen with no texture reads nothing. And rest_of counts a leg's
   slow steps from its new start; a hold on Pallet Town, where no one wanders,
   is counted, and short there fails the walk. A long leg's pieces are as
   even as the shots allow. One fact a case. *)

open OUnit2
open Matchers
open Frlg_overworld
module P = Boulder_press

let width = 240
let height = 160

(* A map texture: gray at each map pixel, so any shift tells. *)
let texture x y = ((x * 7) + (y * 13) + (x * y mod 11)) * 37 mod 256

let shot f : P.image =
  {
    width;
    height;
    pixels =
      String.init (width * height) (fun i ->
          Char.chr (f (i mod width) (i / width)));
  }

(* The screen with the camera [dx], [dy] pixels into the map. *)
let at dx dy = shot (fun x y -> texture (x + dx + 400) (y + dy + 400))

(* [base] with a 16 by 32 white person at ([px], [py]). *)
let with_person (base : P.image) px py =
  shot (fun x y ->
      if x >= px && x < px + 16 && y >= py && y < py + 32 then 255
      else Char.code base.pixels.[(y * width) + x])

let read before after direction =
  Walked_tiles.tiles_walked ~before ~after direction ~max_tiles:4

let reads k = is_some_and (equal_to ~printer:string_of_int k)

let ints =
  equal_to ~printer:(fun l -> String.concat ";" (List.map string_of_int l))

(* A five-tile leg, its second step stalled and its third and fifth slow, of
   which two tiles were walked. *)
let rest =
  Walked_tiles.rest_of ~walked:2
    {
      direction = North;
      tiles = 5;
      to_wall = false;
      tile_ms = 267;
      stop_on_interrupt = false;
      stop_if_blocked = true;
      stalled_steps = [ 2 ];
      slow_steps = [ 3; 5 ];
      slow_step_ms = 400;
    }

(* Pallet Town's "east 2" from below the player's house: no warp, and no one
   wanders onto it. *)
let pallet_east =
  let from =
    Frlg_overworld_fixtures.Frlg_world.place
      Frlg_overworld_fixtures.Frlg_world.pallet "PalletTown" 6 9
  in
  match
    Fixed_legs.plan Frlg_overworld_fixtures.Frlg_world.pallet ~from
      [ { direction = East; tiles = 2 } ]
  with
  | Ok [ leg ] -> leg
  | _ -> failwith "no east 2 from (6, 9)"

let east_2 = Grid_walker.Leg_spec.make ~tile_ms:267 East 2
let east_2_to_wall = Grid_walker.Leg_spec.make ~to_wall:true ~tile_ms:267 East 2

(* Re-declared so a verdict prints when a case fails, and a cause's fields
   are matched one by one. *)
type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

type verdict = Walked_tiles.verdict =
  | Walked_all
  | Hold_rest of int
  | Stopped_short of cause
[@@deriving show]

(* A south 9 to a wall, its seventh step stalled and its second slow. *)
let south_9 =
  {
    (Grid_walker.Leg_spec.make ~to_wall:true ~tile_ms:267 South 9) with
    stalled_steps = [ 7 ];
    slow_steps = [ 2 ];
  }

let piece_tiles spec =
  List.map
    (fun (p : Grid_walker.Leg_spec.t) -> p.tiles)
    (Walked_tiles.pieces spec)

(* The legs a [walk_in_pieces] walked, its walk a fake that only notes them. *)
let walked_whole ~wild ~before =
  let walked = ref [] in
  let walk (spec : Grid_walker.Leg_spec.t) ~before:_ =
    walked := spec.tiles :: !walked;
    Ok ()
  in
  ignore
    (Walked_tiles.walk_in_pieces ~log:ignore ~wild ~walk south_9 ~before
      : (unit, Pokemon_engine.Failure.cause) result);
  List.rev !walked

let stopped_short = function Stopped_short c -> Some c | _ -> None

let () =
  run_test_tt_main
    ("walked_tiles"
    >::: [
           ( "north 3 tiles: the map 48 pixels on" >:: fun _ ->
             assert_that (read (at 0 0) (at 0 (-48)) North) (reads 3) );
           ( "west 2 tiles" >:: fun _ ->
             assert_that (read (at 0 0) (at (-32) 0) West) (reads 2) );
           ( "blocked: the map still" >:: fun _ ->
             assert_that (read (at 0 0) (at 0 0) East) (reads 0) );
           ( "one of two tiles, a person walking by in a corner" >:: fun _ ->
             assert_that
               (read
                  (with_person (at 0 0) 20 10)
                  (with_person (at 0 (-16)) 36 10)
                  North)
               (reads 1) );
           ( "a flat screen: no count" >:: fun _ ->
             assert_that
               (read (shot (fun _ _ -> 90)) (shot (fun _ _ -> 90)) North)
               is_none );
           ( "rest_of: the tiles left" >:: fun _ ->
             assert_that rest.tiles (equal_to ~printer:string_of_int 3) );
           ( "rest_of: a stalled step already walked is gone" >:: fun _ ->
             assert_that rest.stalled_steps (ints []) );
           ( "rest_of: slow steps counted from the new start" >:: fun _ ->
             assert_that rest.slow_steps (ints [ 1; 3 ]) );
           ( "a hold with no warp and no trainer's text is counted" >:: fun _ ->
             assert_that
               (Walked_tiles.counts pallet_east ~seen:false)
               (equal_to true) );
           ( "no one may block Pallet's east 2" >:: fun _ ->
             assert_that
               (Walked_tiles.may_be_blocked
                  Frlg_overworld_fixtures.Frlg_world.pallet pallet_east)
               (equal_to false) );
           ( "a hold a trainer's text follows is not counted" >:: fun _ ->
             assert_that
               (Walked_tiles.counts pallet_east ~seen:true)
               (equal_to false) );
           ( "short where no one wanders: walk_short" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:false
                  ~held_again:false east_2 ~short:(Some 1))
               (matching stopped_short
                  (match_cause ~code:(equal_to "walk_short") ~detail:__
                     ~repeats:__)) );
           ( "short where someone wanders: the rest held again" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:true ~wild:false
                  ~held_again:false east_2 ~short:(Some 1))
               (equal_to ~printer:show_verdict (Hold_rest 1)) );
           ( "short on a leg with wild battles: the rest held again" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:true
                  ~held_again:false east_2 ~short:(Some 1))
               (equal_to ~printer:show_verdict (Hold_rest 1)) );
           ( "a south 8 that read 6, all the shots can count: no count"
           >:: fun _ ->
             assert_that
               (Walked_tiles.short_by
                  { rest with direction = South; tiles = 8 }
                  (Some (at 0 0))
                  (Some (at 0 96)))
               is_none );
           ( "a south 4 that read 3: short by one" >:: fun _ ->
             assert_that
               (Walked_tiles.short_by
                  { rest with direction = South; tiles = 4 }
                  (Some (at 0 0))
                  (Some (at 0 48)))
               (reads 3) );
           ( "short of a wall: the rest held again" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:false
                  ~held_again:false east_2_to_wall ~short:(Some 1))
               (equal_to ~printer:show_verdict (Hold_rest 1)) );
           ( "held again to a wall, nothing moved: at the wall" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:false
                  ~held_again:true east_2_to_wall ~short:(Some 0))
               (equal_to ~printer:show_verdict Walked_all) );
           ( "a south 9: pieces of 5 and 4" >:: fun _ ->
             assert_that (piece_tiles south_9) (ints [ 5; 4 ]) );
           ( "an east 25: pieces of 9, 8 and 8" >:: fun _ ->
             assert_that
               (piece_tiles (Grid_walker.Leg_spec.make ~tile_ms:267 East 25))
               (ints [ 9; 8; 8 ]) );
           ( "a south 6: one piece" >:: fun _ ->
             assert_that
               (piece_tiles (Grid_walker.Leg_spec.make ~tile_ms:267 South 6))
               (ints [ 6 ]) );
           ( "the wall after the last piece only" >:: fun _ ->
             assert_that
               (List.map
                  (fun (p : Grid_walker.Leg_spec.t) -> p.to_wall)
                  (Walked_tiles.pieces south_9))
               (equal_to [ false; true ]) );
           ( "a stalled step goes with its piece, counted from its start"
           >:: fun _ ->
             assert_that
               (List.map
                  (fun (p : Grid_walker.Leg_spec.t) -> p.stalled_steps)
                  (Walked_tiles.pieces south_9))
               (equal_to [ []; [ 2 ] ]) );
           ( "a slow step goes with its piece" >:: fun _ ->
             assert_that
               (List.map
                  (fun (p : Grid_walker.Leg_spec.t) -> p.slow_steps)
                  (Walked_tiles.pieces south_9))
               (equal_to [ [ 2 ]; [] ]) );
           ( "no first shot: the leg walked whole" >:: fun _ ->
             assert_that (walked_whole ~wild:true ~before:None) (ints [ 9 ]) );
           ( "no wild battles: the leg walked whole" >:: fun _ ->
             assert_that
               (walked_whole ~wild:false ~before:(Some (at 0 0)))
               (ints [ 9 ]) );
         ])
