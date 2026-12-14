(* Sv_readers.Map_shift on map windows of console fly runs (the 2026-12-13
   academy-clavell testing runs 1 to 8, frames one second apart while the map's
   cursor moved): fixtures/map_shift/windows.pgm stacks 33 windows top to
   bottom, each the 640x360 frame's (180, 92) to (555, 290) in gray (OpenCV
   BGR2GRAY), which is Map_shift.box shrunk by 3. The windows, by index:

   0-1 run 1 frames 9-10, 2-3 run 1 20-21, 4-5 run 2 14-15, 6-9 run 3 42-45,
   10-11 run 4 43-44, 12-14 run 6 37-39, 15-16 run 7 28-29, 17-19 run 7 35-37,
   20-22 run 8 37-39, 23-24 run 8 58-59, 25-26 run 8 61-62, 27-28 run 3 38-39
   (the coast, then the sea alone), 29 run 3 frame 25 (the overworld, no map),
   30 run 3 frame 33 (snow), 31-32 run 4 36-37.

   Each pair's move is OpenCV's matchTemplate of 80x50 patches of the later
   window in the earlier one (TM_CCOEFF_NORMED over 0.8, the patches agreeing),
   as the cursor's move: the map's, reversed. *)

open OUnit2
open Matchers
open Sv_readers

let read_file path = In_channel.with_open_bin path In_channel.input_all
let window_w = 375
let window_h = 198

let sheet =
  lazy
    (match Gray_pgm.decode (read_file "fixtures/map_shift/windows.pgm") with
    | Ok p -> p
    | Error e -> failwith ("windows.pgm: " ^ e))

let window k =
  let size = window_w * window_h in
  let pixels = String.sub (Lazy.force sheet).pixels (k * size) size in
  { Gray_pgm.width = window_w; height = window_h; pixels }

type pair = { before : int; after : int; east : float; north : float }

let pair before after east north = { before; after; east; north }

(* Pans along one axis, snaps onto a Center (a label or menu showing), the
   cursor still, and both axes at once. *)
let moved =
  [
    pair 0 1 (-130.) 0.;
    pair 2 3 82. (-20.);
    pair 4 5 (-108.) 0.;
    pair 6 7 80. (-10.);
    pair 7 8 (-1.) (-20.);
    pair 8 9 0. 0.;
    pair 10 11 10. (-40.);
    pair 12 13 (-90.) 40.;
    pair 13 14 2. 48.;
    pair 15 16 (-140.) 0.;
    pair 17 18 (-40.) 0.;
    pair 18 19 (-11.) (-20.);
    pair 20 21 110. 0.;
    pair 21 22 (-10.) 57.;
    pair 23 24 (-2.) 111.;
    pair 25 26 (-3.) 59.;
    pair 31 32 (-60.) (-128.);
  ]

let name p = Printf.sprintf "%d-%d" p.before p.after

let report ~label (s : Map_shift.shift) =
  Printf.printf
    "map_shift %s: (%.0f, %.0f) at %.3f, margin %.3f (min %.2f, %.2f)\n" label
    s.east s.north s.score s.margin Map_shift.min_score Map_shift.min_margin

let locate ~before ~after ~expected =
  Map_shift.locate ~expected ~before:(window before) ~after:(window after)

let measure ~before ~after ~expected =
  Map_shift.measure ~expected ~before:(window before) ~after:(window after)

(* Within 3 px each axis: the patches' matches and this one differ by up to
   2 px where a label fades in. *)
let near p (s : Map_shift.shift) =
  assert_that s.east (float_equal ~epsilon:3. p.east);
  assert_that s.north (float_equal ~epsilon:3. p.north)

let measured p ~expected =
  let { before; after; _ } = p in
  Option.iter (report ~label:(name p)) (locate ~before ~after ~expected);
  assert_that (measure ~before ~after ~expected) (is_some_and (near p))

(* The pulses' model off by a fifth, as the console's long pans were. *)
let test_moves_with_a_short_guess _ =
  List.iter
    (fun p -> measured p ~expected:(0.8 *. p.east, 0.8 *. p.north))
    moved

(* Off by a third and 20 px across. *)
let test_moves_with_a_long_guess _ =
  List.iter
    (fun p ->
      measured p ~expected:((1.3 *. p.east) +. 20., (1.3 *. p.north) -. 20.))
    moved

let refused ~label ~before ~after ~expected =
  Option.iter (report ~label) (locate ~before ~after ~expected);
  assert_that (measure ~before ~after ~expected) is_none

(* The sea's stripes match many moves nearly alike. *)
let test_sea_is_refused _ =
  refused ~label:"sea" ~before:27 ~after:28 ~expected:(20., -100.)

let test_other_places_are_refused _ =
  List.iter
    (fun (before, after, expected) ->
      refused
        ~label:(Printf.sprintf "other %d-%d" before after)
        ~before ~after ~expected)
    [
      (30, 26, (0., 0.));
      (0, 26, (100., 0.));
      (26, 0, (0., 100.));
      (12, 3, (50., 50.));
      (16, 22, (-100., 0.));
      (5, 10, (0., -100.));
    ]

let test_no_map_is_refused _ =
  refused ~label:"no map" ~before:29 ~after:30 ~expected:(0., 0.)

let test_flat_window _ =
  let flat =
    { (window 0) with pixels = String.make (window_w * window_h) 'x' }
  in
  assert_that
    (Map_shift.locate ~expected:(0., 0.) ~before:flat ~after:(window 0))
    is_none

(* Native columns of 0, 30 and 60: each 3x3 block's mean is 30. *)
let test_window_of_native _ =
  let w = Map_shift.box.w and h = Map_shift.box.h in
  let native : Gray_pgm.t =
    {
      width = w;
      height = h;
      pixels = String.init (w * h) (fun i -> Char.chr (i mod w mod 3 * 30));
    }
  in
  assert_that
    (Map_shift.window_of native)
    (is_some_and (fun (p : Gray_pgm.t) ->
         assert_that p.width (equal_to window_w);
         assert_that p.height (equal_to window_h);
         assert_that p.pixels
           (equal_to (String.make (window_w * window_h) (Char.chr 30)))))

let test_window_of_wrong_size _ =
  assert_that (Map_shift.window_of (window 0)) is_none

let () =
  run_test_tt_main
    ("map_shift"
    >::: [
           "moves with a short guess" >:: test_moves_with_a_short_guess;
           "moves with a long guess" >:: test_moves_with_a_long_guess;
           "sea is refused" >:: test_sea_is_refused;
           "other places are refused" >:: test_other_places_are_refused;
           "no map is refused" >:: test_no_map_is_refused;
           "flat window" >:: test_flat_window;
           "window of native pixels" >:: test_window_of_native;
           "window of the wrong size" >:: test_window_of_wrong_size;
         ])
