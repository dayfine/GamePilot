(* Boulder_press: a tap read from gray shots (the map scrolled, or only the
   two tiles ahead changed); Boulder_push: a push of n tiles, two taps a tile,
   a stopped tap tried once more, and where it leaves the player. *)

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
  ]

let walk = { Press.scrolled = true; boulder_moved = false }
let push = { Press.scrolled = false; boulder_moved = true }
let nothing = { Press.scrolled = false; boulder_moved = false }

(* Fake steps: the reads in order, and how often an interrupt was cleared. *)
let steps reads =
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

let args_cases =
  [
    ( "args: activate left out is false" >:: fun _ ->
      assert_that
        (Strength_push.args_of
           (Yojson.Safe.Util.to_assoc
              (Yojson.Safe.from_string {|{"direction": "south", "tiles": 2}|})))
        (is_ok_and_holds
           (equal_to
              { Strength_push.direction = South; tiles = 2; activate = false }))
    );
    ( "args: tiles 0 is bad_args" >:: fun _ ->
      assert_that
        (Strength_push.args_of
           (Yojson.Safe.Util.to_assoc
              (Yojson.Safe.from_string {|{"direction": "south", "tiles": 0}|})))
        is_error );
  ]

let () =
  run_test_tt_main ("boulder push" >::: read_cases @ push_cases @ args_cases)
