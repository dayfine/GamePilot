(* Walked_tiles.tiles_walked on made-up shots: a textured map scrolled k tiles
   reads k; a still map 0; a person walking near the edge does not change the
   count; a screen with no texture reads nothing. And rest_of counts a leg's
   slow steps from its new start; a hold on Pallet Town, where no one wanders,
   is counted, and short there fails the walk. One fact a case. *)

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

type reading = Walked_tiles.reading = All | Short of int | Unclear
[@@deriving show]

type verdict = Walked_tiles.verdict =
  | Walked_all
  | At_wall
  | Hold_rest of int
  | Stopped_short of cause
[@@deriving show]

(* A sequence of screen shots in place of a daemon: each shot call takes the
   next image from [images], returning the last one once exhausted. Returns
   what [f] produced and the timeouts of waits that nothing ended. *)
let on_screens (images : P.image list) f =
  let remaining = ref images in
  let current = ref (List.hd images) in
  let probe_of (image : P.image) =
    Wire.Gray_pixels
      { width = image.width; height = image.height; pixels = image.pixels }
  in
  let frame_of image : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = [ ((List.hd P.probes).id, probe_of image) ] }
  in
  let waits = ref [] in
  let await pred ms =
    let frame = frame_of !current in
    if pred frame || pred frame then Effects.Holds frame
    else (
      waits := ms :: !waits;
      Timeout)
  in
  let subscribe () =
    match !remaining with
    | img :: rest ->
        current := img;
        remaining := rest
    | [] -> ()
  in
  let effc (type a) (e : a Effect.t) =
    let answer (v : a) =
      Some
        (fun (k : (a, _) Effect.Deep.continuation) -> Effect.Deep.continue k v)
    in
    match e with
    | Effects.Await (pred, ms) -> answer (await pred ms)
    | Effects.Subscribe _ ->
        subscribe ();
        answer []
    | Effects.Unsubscribe _ -> answer []
    | _ -> None
  in
  let result = Effect.Deep.try_with f () { effc } in
  (result, List.rev !waits)

let on_still_screen image f = on_screens [ image ] f
let flat_screen = shot (fun _ _ -> 90)

(* A leg to a wall it already stands at: the hold, and the rest held again. *)
let walked_at_wall () =
  on_still_screen (at 0 0) (fun () ->
      Walked_tiles.walk_rest ~log:ignore ~may_be_blocked:false ~wild:false
        ~late_battle:false ~hold:ignore
        { spec = east_2_to_wall; before = Some (at 0 0); holds = 1 })

(* A wild open leg after a late battle: first shot reads 1 of 2 tiles so the
   remaining tile is held again, then the retry's shot is unclear. *)
let retried_after_late_battle () =
  let retried = ref [] in
  let hold (spec : Grid_walker.Leg_spec.t) =
    retried := spec.tiles :: !retried
  in
  let result, _ =
    on_screens
      [ at 16 0; flat_screen ]
      (fun () ->
        Walked_tiles.walk_rest ~log:ignore ~may_be_blocked:false ~wild:true
          ~late_battle:true ~hold
          { spec = east_2; before = Some (at 0 0); holds = 1 })
  in
  (result, List.rev !retried)

let unclear_first_after_late_battle () =
  fst
    (on_screens [ flat_screen ] (fun () ->
         Walked_tiles.walk_rest ~log:ignore ~may_be_blocked:false ~wild:true
           ~late_battle:true ~hold:ignore
           { spec = east_2; before = Some (at 0 0); holds = 1 }))

let stopped_short = function Stopped_short c -> Some c | _ -> None
let error_cause = function Error c -> Some c | Ok _ -> None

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
           ( "a hold with no warp is counted" >:: fun _ ->
             assert_that (Walked_tiles.counts pallet_east) (equal_to true) );
           ( "no one may block Pallet's east 2" >:: fun _ ->
             assert_that
               (Walked_tiles.may_be_blocked
                  Frlg_overworld_fixtures.Frlg_world.pallet pallet_east)
               (equal_to false) );
           ( "short where no one wanders: walk_short" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:false
                  ~late_battle:false ~holds:1 east_2 (Short 1))
               (matching stopped_short
                  (match_cause ~code:(equal_to "walk_short") ~detail:__
                     ~repeats:__)) );
           ( "short where someone wanders: the rest held again" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:true ~wild:false
                  ~late_battle:false ~holds:1 east_2 (Short 1))
               (equal_to ~printer:show_verdict (Hold_rest 1)) );
           ( "short on a leg with wild battles: the rest held again" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:true
                  ~late_battle:false ~holds:1 east_2 (Short 1))
               (equal_to ~printer:show_verdict (Hold_rest 1)) );
           ( "a south 8 that read 6, all the shots can count: no count"
           >:: fun _ ->
             assert_that
               (Walked_tiles.reading
                  { rest with direction = South; tiles = 8 }
                  (Some (at 0 0))
                  (Some (at 0 96)))
               (equal_to ~printer:show_reading Unclear) );
           ( "a south 4 that read 3: short by one" >:: fun _ ->
             assert_that
               (Walked_tiles.reading
                  { rest with direction = South; tiles = 4 }
                  (Some (at 0 0))
                  (Some (at 0 48)))
               (equal_to ~printer:show_reading (Short 3)) );
           ( "no clear count on an open leg: taken as walked" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:true
                  ~late_battle:false ~holds:1 east_2 Unclear)
               (equal_to ~printer:show_verdict Walked_all) );
           ( "no clear count after a battle seen late: walk_uncounted"
           >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:true
                  ~late_battle:true ~holds:1 east_2 Unclear)
               (matching stopped_short
                  (match_cause
                     ~code:(equal_to "walk_uncounted")
                     ~detail:__ ~repeats:__)) );
           ( "short of a wall: the rest held again" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:false
                  ~late_battle:false ~holds:1 east_2_to_wall (Short 1))
               (equal_to ~printer:show_verdict (Hold_rest 1)) );
           ( "held again to a wall, nothing moved: at the wall" >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:false ~wild:false
                  ~late_battle:false ~holds:2 east_2_to_wall (Short 0))
               (equal_to ~printer:show_verdict At_wall) );
           ( "held again to a wall where someone wanders: held once more"
           >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:true ~wild:false
                  ~late_battle:false ~holds:2 east_2_to_wall (Short 0))
               (equal_to ~printer:show_verdict (Hold_rest 0)) );
           ( "the last hold again where someone wanders: at the wall"
           >:: fun _ ->
             assert_that
               (Walked_tiles.verdict ~may_be_blocked:true ~wild:false
                  ~late_battle:false
                  ~holds:(Walked_tiles.max_retries + 1)
                  east_2_to_wall (Short 0))
               (equal_to ~printer:show_verdict At_wall) );
           ( "a leg to the wall it stands at: walked" >:: fun _ ->
             assert_that (fst (walked_at_wall ())) is_ok );
           ( "at a wall: the gap before the hold again, then the bump's end"
           >:: fun _ ->
             assert_that
               (snd (walked_at_wall ()))
               (ints [ Walked_tiles.retry_gap_ms 1; 550 ]) );
           ( "walk_rest: unclear first shot after late_battle fails \
              walk_uncounted"
           >:: fun _ ->
             assert_that
               (unclear_first_after_late_battle ())
               (matching error_cause
                  (match_cause
                     ~code:(equal_to "walk_uncounted")
                     ~detail:__ ~repeats:__)) );
           ( "walk_rest: retry after late_battle with unclear shot succeeds"
           >:: fun _ -> assert_that (fst (retried_after_late_battle ())) is_ok
           );
           ( "walk_rest: retry after late_battle holds the remaining tile"
           >:: fun _ ->
             assert_that (snd (retried_after_late_battle ())) (ints [ 1 ]) );
         ])
