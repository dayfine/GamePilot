(* Walked_tiles.tiles_walked on made-up shots: a textured map scrolled k tiles
   reads k; a still map 0; a person walking near the edge does not change the
   count; a screen with no texture reads nothing. And rest_of counts a leg's
   slow steps from its new start. One fact a case. *)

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
         ])
