(* Digit_shapes on the Pokédex counts' grey pixels as the daemon's
   [core.gray_pixels@1] gave them from console A's frames of 2026-12-05
   (fixtures/dex-counts/<frame>.<count>.pgm: Scarlet in Traditional Chinese's
   thin digits, Violet in English's bold ones, on the home, the Paldea book,
   the Kitakami book and the Paldea book again after R went round), and on
   numbers drawn in DIN Alternate Bold and Hiragino Sans W3 on the counts'
   grey (synthetic-<font>-<number>.pgm), digits the captures do not show. Each
   box also reads the same with its greys scaled by 0.9 and 1.1, moved by 12
   either way, taken 10% toward mid-grey, and moved a pixel left or right. *)

open OUnit2
open Matchers

let read_pgm path =
  let ic = open_in_bin path in
  let magic = input_line ic in
  let width, height =
    Scanf.sscanf (input_line ic) "%d %d" (fun w h -> (w, h))
  in
  let _max = input_line ic in
  let pixels = really_input_string ic (width * height) in
  close_in ic;
  assert_that magic (equal_to ~printer:Fun.id "P5");
  { Sv_readers.Digit_shapes.width; height; pixels }

let expected =
  [
    ("scarlet-01-dex-home.caught", 238);
    ("scarlet-01-dex-home.battled", 242);
    ("scarlet-02-dex-paldea.caught", 238);
    ("scarlet-02-dex-paldea.battled", 242);
    ("scarlet-05-kitakami.caught", 125);
    ("scarlet-05-kitakami.battled", 126);
    ("scarlet-07-book-after-r.caught", 238);
    ("scarlet-07-book-after-r.battled", 242);
    ("violet-01-dex-home.caught", 238);
    ("violet-01-dex-home.battled", 241);
    ("violet-02-dex-paldea.caught", 238);
    ("violet-02-dex-paldea.battled", 241);
    ("violet-05-kitakami.caught", 125);
    ("violet-05-kitakami.battled", 127);
    ("synthetic-din-bold-1999", 1999);
    ("synthetic-din-bold-2147", 2147);
    ("synthetic-din-bold-4070", 4070);
    ("synthetic-din-bold-5683", 5683);
    ("synthetic-hiragino-w3-1999", 1999);
    ("synthetic-hiragino-w3-2147", 2147);
    ("synthetic-hiragino-w3-4070", 4070);
    ("synthetic-hiragino-w3-5683", 5683);
  ]

let map_grey f (g : Sv_readers.Digit_shapes.gray) =
  {
    g with
    pixels =
      String.map
        (fun c ->
          Char.chr
            (max 0
               (min 255
                  (int_of_float (Float.round (f (float_of_int (Char.code c))))))))
        g.pixels;
  }

(* The box moved [dx] pixels, the edge column repeated. *)
let moved dx (g : Sv_readers.Digit_shapes.gray) =
  {
    g with
    pixels =
      String.init (g.width * g.height) (fun i ->
          let x = (i mod g.width) - dx and y = i / g.width in
          g.pixels.[(y * g.width) + max 0 (min (g.width - 1) x)]);
  }

let mid = 128.

let variants =
  [
    ("as captured", Fun.id);
    ("dimmer", map_grey (fun v -> v *. 0.9));
    ("brighter", map_grey (fun v -> v *. 1.1));
    ("minus 12", map_grey (fun v -> v -. 12.));
    ("plus 12", map_grey (fun v -> v +. 12.));
    ("toward grey", map_grey (fun v -> v +. (0.1 *. (mid -. v))));
    ("left 1", moved (-1));
    ("right 1", moved 1);
  ]

let cases (name, want) =
  let g = read_pgm ("fixtures/dex-counts/" ^ name ^ ".pgm") in
  List.map
    (fun (how, change) ->
      Printf.sprintf "%s %s" name how >:: fun _ ->
      assert_that
        (Sv_readers.Digit_shapes.number (change g))
        (equal_to ~printer:[%show: int option] (Some want)))
    variants

let blank _ =
  assert_that
    (Sv_readers.Digit_shapes.number
       { width = 102; height = 38; pixels = String.make (102 * 38) 'Z' })
    (equal_to ~printer:[%show: int option] None)

let () =
  run_test_tt_main
    ("SV digit shapes"
    >::: ("a box with no contrast reads no number" >:: blank)
         :: List.concat_map cases expected)
