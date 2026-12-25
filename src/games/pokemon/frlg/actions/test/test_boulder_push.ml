(* Boulder_press: a tap read from gray shots (the map scrolled, or only the
   two tiles ahead changed); Boulder_push: a push of n tiles, two taps a tile,
   a stopped tap tried once more, a last tile that is a floor switch, the still
   shot after a tap, and where a push leaves the player. *)

open OUnit2
open Matchers
open Frlg_actions
module Press = Frlg_overworld.Boulder_press

let width = 240
let height = 160

(* A shot: [f x y] gray at each game pixel. *)
let shot f : Press.image =
  {
    width;
    height;
    pixels =
      String.init (width * height) (fun i ->
          Char.chr (f (i mod width) (i / width)));
  }

let floor = shot (fun x y -> (x + y) mod 2 * 40)

(* The map a tile on: the floor's pattern shifted. *)
let scrolled = shot (fun x y -> (x + y + 1) mod 2 * 40)

(* A boulder (white) on the tile south of the player, then the one after. *)
let boulder_at row =
  shot (fun x y ->
      if x >= 112 && x < 128 && y >= 72 + (row * 16) && y < 88 + (row * 16) then
        255
      else (x + y) mod 2 * 40)

let read before after = Press.read ~before ~after South

(* [base] with a person (16 by 32, white) in the top left corner: one who
   turned there, as Mt. Ember's Picnicker beside its second boulder. *)
let with_corner_person base =
  shot (fun x y ->
      if x >= 24 && x < 40 && y >= 8 && y < 40 then 255
      else Char.code base.Press.pixels.[(y * width) + x])

let read_cases =
  [
    ( "a still screen: nothing moved" >:: fun _ ->
      assert_that (read floor floor)
        (equal_to { Press.scrolled = false; boulder_moved = false }) );
    ( "the map a tile on: walked" >:: fun _ ->
      assert_that (read floor scrolled).scrolled (equal_to true) );
    ( "the boulder a tile on, the map still: pushed" >:: fun _ ->
      assert_that
        (read (boulder_at 1) (boulder_at 2))
        (equal_to { Press.scrolled = false; boulder_moved = true }) );
    ( "a person turning in a corner: not a walk" >:: fun _ ->
      assert_that
        (read floor (with_corner_person floor))
        (equal_to { Press.scrolled = false; boulder_moved = false }) );
    ( "pushed while a person turns in a corner: pushed" >:: fun _ ->
      assert_that
        (read (boulder_at 1) (with_corner_person (boulder_at 2)))
        (equal_to { Press.scrolled = false; boulder_moved = true }) );
  ]

let walk = { Press.scrolled = true; boulder_moved = false }
let push = { Press.scrolled = false; boulder_moved = true }
let nothing = { Press.scrolled = false; boulder_moved = false }

(* Fake steps: the reads in order, how often an interrupt was cleared, and
   [onto_switch]'s answer to a tap onto a switch (a push by default). *)
let steps ?(onto_switch = Ok push) reads =
  let left = ref reads and cleared = ref 0 in
  let press _ =
    match !left with
    | r :: rest ->
        left := rest;
        r
    | [] -> nothing
  in
  ( {
      Boulder_push.press;
      press_onto_switch = (fun _ -> onto_switch);
      clear_interrupt =
        (fun () ->
          incr cleared;
          true);
    },
    cleared )

let push_of reads tiles =
  let s, cleared = steps reads in
  let result = Boulder_push.push_tiles s South tiles in
  (result, !cleared)

(* A push whose last tile is a floor switch. *)
let switch_push ?onto_switch reads tiles =
  Boulder_push.push_tiles ~onto_switch:true
    (fst (steps ?onto_switch reads))
    South tiles

let switch_cases =
  [
    ( "a switch on the last tile: only its push is the switch's tap" >:: fun _ ->
      assert_that
        (switch_push [ push; walk; walk ] 2)
        (equal_to { Boulder_push.walked = 2; failure = None }) );
    ( "the switch's words not shown: stopped behind the boulder" >:: fun _ ->
      assert_that
        (switch_push ~onto_switch:(Error "not said") [ push; walk; walk ] 2)
        (equal_to
           { Boulder_push.walked = 1; failure = Some "tile 2 of 2: not said" })
    );
    ( "the boulder did not reach the switch: stopped" >:: fun _ ->
      assert_that (switch_push ~onto_switch:(Ok nothing) [] 1).walked
        (equal_to 0) );
  ]

let push_cases =
  [
    ( "two tiles: push, walk, push, walk" >:: fun _ ->
      assert_that
        (push_of [ push; walk; push; walk ] 2)
        (equal_to ({ Boulder_push.walked = 2; failure = None }, 0)) );
    ( "a tap stopped once: cleared, tried again" >:: fun _ ->
      assert_that
        (push_of [ nothing; push; walk ] 1)
        (equal_to ({ Boulder_push.walked = 1; failure = None }, 1)) );
    ( "no boulder ahead: the push tap walked, and again once cleared"
    >:: fun _ ->
      assert_that
        (fst (push_of [ walk; walk ] 1))
        (equal_to
           {
             Boulder_push.walked = 1;
             failure =
               Some
                 "tile 1 of 1: the tap to push walked the player a tile: no \
                  boulder ahead.";
           }) );
    ( "a stuck boulder: nothing moved twice" >:: fun _ ->
      assert_that
        (fst (push_of [ walk; push; walk; nothing; nothing ] 2)).walked
        (equal_to 1) );
    ( "walked two tiles south, facing south" >:: fun _ ->
      let at : Pokemon_engine.Pose.observed =
        {
          at_map = "SeafoamIslands_B3F";
          at_tile = { x = 5; y = 5 };
          faces = None;
        }
      in
      assert_that
        (Boulder_push.walked_to at South 2)
        (equal_to { at with at_tile = { x = 5; y = 7 }; faces = Some South }) );
  ]

(* The still shot from shots given in order ([None] a missing one): the shot
   returned, and how many were taken. *)
let still_of shots =
  let left = ref shots and taken = ref 0 in
  let shot () =
    incr taken;
    match !left with
    | s :: rest ->
        left := rest;
        s
    | [] -> None
  in
  let got = Boulder_push.still_shot ~shot ~pause:ignore in
  (got, !taken)

let still_cases =
  [
    ( "two alike: the second, after two shots" >:: fun _ ->
      assert_that
        (still_of [ Some scrolled; Some floor; Some floor ])
        (equal_to (Some floor, 3)) );
    ( "no first shot: none, and no polling" >:: fun _ ->
      assert_that (still_of [ None; Some floor ]) (equal_to (None, 1)) );
    ( "a missing shot: the last good one kept, polling stopped" >:: fun _ ->
      assert_that
        (still_of [ Some floor; Some scrolled; None; Some scrolled ])
        (equal_to (Some scrolled, 3)) );
    ( "never still: the last of the polls" >:: fun _ ->
      let flicker =
        List.init (Boulder_push.still_polls + 1) (fun i ->
            Some (if i mod 2 = 0 then floor else scrolled))
      in
      assert_that (still_of flicker)
        (equal_to
           ( List.nth flicker Boulder_push.still_polls,
             Boulder_push.still_polls + 1 )) );
  ]

let args_of json =
  Strength_push.args_of
    (Yojson.Safe.Util.to_assoc (Yojson.Safe.from_string json))

let room_door : Pokemon_engine.Pose.observed =
  {
    at_map = "SevenIsland_SevaultCanyon_TanobyKey";
    at_tile = { x = 7; y = 13 };
    faces = Some North;
  }

let args_cases =
  [
    ( "args: a switch and its words" >:: fun _ ->
      assert_that
        (args_of
           {|{"direction": "south", "tiles": 2, "onto_switch": true,
              "expect": ["A rumble"]}|})
        (is_ok_and_holds
           (equal_to
              {
                Strength_push.walk_first = [];
                direction = South;
                tiles = 2;
                activate = false;
                onto_switch = true;
                expect = [ "A rumble" ];
              })) );
    ( "args: the walk behind the boulder" >:: fun _ ->
      assert_that
        (Result.map
           (Strength_push.behind_boulder room_door)
           (args_of
              {|{"walk_first": [{"direction": "north", "tiles": 3},
                                {"direction": "east", "tiles": 2}],
                 "direction": "north", "tiles": 1}|}))
        (is_ok_and_holds
           (equal_to
              { room_door with at_tile = { x = 9; y = 10 }; faces = Some East }))
    );
    ( "args: a walk to the boulder through a warp is bad_args" >:: fun _ ->
      assert_that
        (args_of
           {|{"walk_first": [{"direction": "north", "tiles": 1, "warp": true}],
              "direction": "north", "tiles": 1}|})
        is_error );
    ( "args: words with no switch are bad_args" >:: fun _ ->
      assert_that
        (args_of {|{"direction": "south", "tiles": 2, "expect": ["A"]}|})
        is_error );
    ( "args: activate left out is false" >:: fun _ ->
      assert_that
        (Strength_push.args_of
           (Yojson.Safe.Util.to_assoc
              (Yojson.Safe.from_string {|{"direction": "south", "tiles": 2}|})))
        (is_ok_and_holds
           (equal_to
              {
                Strength_push.walk_first = [];
                direction = South;
                tiles = 2;
                activate = false;
                onto_switch = false;
                expect = [];
              })) );
    ( "args: tiles 0 is bad_args" >:: fun _ ->
      assert_that
        (Strength_push.args_of
           (Yojson.Safe.Util.to_assoc
              (Yojson.Safe.from_string {|{"direction": "south", "tiles": 0}|})))
        is_error );
  ]

let () =
  run_test_tt_main
    ("boulder push"
    >::: read_cases @ push_cases @ switch_cases @ still_cases @ args_cases)
