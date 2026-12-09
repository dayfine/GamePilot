(* Walked_tiles.tiles_walked on made-up shots: a textured map scrolled k tiles
   reads k; a still map 0; a person walking near the edge does not change the
   count; a screen with no texture reads nothing. And rest_of counts a leg's
   slow steps from its new start. *)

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
  match Walked_tiles.tiles_walked ~before ~after direction ~max_tiles:4 with
  | Some k -> string_of_int k
  | None -> "none"

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "walked_tiles"
    [
      case "north 3 tiles: the map 48 pixels on"
        (fun () -> read (at 0 0) (at 0 (-48)) North)
        "3";
      case "west 2 tiles" (fun () -> read (at 0 0) (at (-32) 0) West) "2";
      case "blocked: the map still" (fun () -> read (at 0 0) (at 0 0) East) "0";
      case "one of two tiles, a person walking by in a corner"
        (fun () ->
          read
            (with_person (at 0 0) 20 10)
            (with_person (at 0 (-16)) 36 10)
            North)
        "1";
      case "a flat screen: no count"
        (fun () -> read (shot (fun _ _ -> 90)) (shot (fun _ _ -> 90)) North)
        "none";
      case "rest_of: slow steps from the new start"
        (fun () ->
          let spec : Grid_walker.Leg_spec.t =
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
          in
          let r = Walked_tiles.rest_of spec ~walked:2 in
          Printf.sprintf "%d [%s] [%s]" r.tiles
            (String.concat ";" (List.map string_of_int r.stalled_steps))
            (String.concat ";" (List.map string_of_int r.slow_steps)))
        "3 [] [1;3]";
    ]
