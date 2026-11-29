(* The no-signal reader on console A's capture of its card's colour bars with no
   HDMI signal (images/no-signal-bars.png, 2026-11-29, issue #417) and on every
   other frame kept: console B's HOME, user select, black, Game Freak intro and
   FireRed load menu on the GBA picture (fixtures/switch.probes.jsonl), and the
   same with System Settings, the keyboards and PLZA's and BDSP's full-screen
   frames on the whole frame (fixtures/no_signal.probes.jsonl). Then on each
   frame with its colours shifted as another capture card might show them
   (switch.shifted.probes.jsonl, the bars alone in
   no_signal.shifted.probes.jsonl; regen_fixture.sh: brightness times 0.9 and
   1.1, one channel plus or minus 12, 10% toward mid-grey). Only the bars read
   as no signal. The margins tests hold the headroom against No_signal's
   thresholds (on 160 at least, off 96 at most, stddev sum 10 at most): the
   bars read on 253, off 10, stddev 0; shifted, on 228, off 22 at worst. *)

open OUnit2
open Matchers
open Switch

(* Re-declared so [ppx_test_matcher] derives [match_margins] and [show] prints
   a mismatch. *)
type margins = No_signal.margins = {
  weakest_on : float;
  strongest_off : float;
  noisiest : float;
}
[@@deriving test_matcher, show]

module Float_order = struct
  type t = float

  let compare = Float.compare
  let show = string_of_float
end

let gba = Image_probe_fixtures.read_image_probes "switch.probes.jsonl"

let gba_shifted =
  Image_probe_fixtures.read_image_probes "switch.shifted.probes.jsonl"

let native = Image_probe_fixtures.read_image_probes "no_signal.probes.jsonl"

let native_shifted =
  Image_probe_fixtures.read_image_probes "no_signal.shifted.probes.jsonl"

let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let is_bars image = Filename.basename image = "no-signal-bars.png"

(* The bars' margins among [fixtures], one per bars frame. *)
let bars_margins fixtures =
  List.filter_map
    (fun (image, probes) ->
      if is_bars image then No_signal.margins (frame probes) else None)
    fixtures

let unshifted_bars =
  match_margins ~weakest_on:(float_equal 253.) ~strongest_off:(float_equal 10.)
    ~noisiest:(float_equal 0.)

(* Every shifted bars frame within the headroom, the worst at it. *)
let shifted_bars margins =
  assert_that margins (size_is 9);
  assert_that margins
    (each
       (match_margins
          ~weakest_on:(ge (module Float_order) 228.)
          ~strongest_off:(le (module Float_order) 22.)
          ~noisiest:(float_equal 0.)));
  assert_that
    (List.fold_left Float.min Float.infinity
       (List.map (fun g -> g.weakest_on) margins))
    (float_equal 228.);
  assert_that
    (List.fold_left Float.max Float.neg_infinity
       (List.map (fun g -> g.strongest_off) margins))
    (float_equal 22.)

let test_thresholds _ =
  assert_that No_signal.on_min (float_equal 160.);
  assert_that No_signal.off_max (float_equal 96.);
  assert_that No_signal.max_stddev_sum (float_equal 10.)

let test_bars_native _ =
  assert_that (bars_margins native) (elements_are [ unshifted_bars ])

let test_bars_gba _ =
  assert_that (bars_margins gba) (elements_are [ unshifted_bars ])

let test_bars_native_shifted _ = shifted_bars (bars_margins native_shifted)
let test_bars_gba_shifted _ = shifted_bars (bars_margins gba_shifted)

(* One test per image: shown on the bars alone. *)
let shown_tests viewport fixtures =
  List.map
    (fun (image, probes) ->
      viewport ^ ": " ^ image >:: fun _ ->
      assert_that
        (No_signal.shown (frame probes))
        (equal_to ~printer:string_of_bool (is_bars image)))
    fixtures

let () =
  run_test_tt_main
    ("no_signal"
    >::: [
           "the thresholds" >:: test_thresholds;
           "the bars on the whole frame: margins" >:: test_bars_native;
           "the bars on the GBA picture: margins" >:: test_bars_gba;
           "the bars shifted, on the whole frame: margins"
           >:: test_bars_native_shifted;
           "the bars shifted, on the GBA picture: margins"
           >:: test_bars_gba_shifted;
         ]
         @ shown_tests "whole frame" native
         @ shown_tests "whole frame, shifted" native_shifted
         @ shown_tests "GBA picture" gba
         @ shown_tests "GBA picture, shifted" gba_shifted)
