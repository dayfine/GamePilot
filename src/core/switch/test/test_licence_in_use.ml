(* The licence reader on console B's captures of error 2819-0042
   (images/licence-in-use/, 2026-12-23) and, not shown, on the frame before it,
   the HOME screens after it, Silph Co.'s first floor by its stairs (LeafGreen,
   2026-12-24, once taken for the error), the other Switch screens kept in images/ and
   FRLG's battles, dialogs, menus and fades. Then the captures of
   images/licence-in-use/ with their colours shifted (regen_fixture.sh). The
   shares tests hold the headroom. *)

open OUnit2
open Matchers
open Switch

(* Re-declared so [ppx_test_matcher] derives [match_shares] and [show] prints a
   mismatch. *)
type shares = Licence_in_use.shares = {
  ok_edge : float;
  long_line : float;
  line_above : float;
  beside : float;
  below : float;
}
[@@deriving test_matcher, show]

type limits = Licence_in_use.limits = {
  ok_edge_min : float;
  long_line_min : float;
  long_line_max : float;
  line_above_max : float;
  beside_min : float;
  below_min : float;
}
[@@deriving test_matcher, show]

module Float_order = struct
  type t = float

  let compare = Float.compare
  let show = string_of_float
end

let captures =
  Image_probe_fixtures.read_image_probes "licence_in_use.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "licence_in_use.shifted.probes.jsonl"

let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }

let is_suspended image =
  String.starts_with ~prefix:"suspended-" (Filename.basename image)

let suspended_shares fixtures =
  List.filter_map
    (fun (image, probes) ->
      if is_suspended image then Licence_in_use.shares (frame probes) else None)
    fixtures

let at_least v = ge (module Float_order) v
let at_most v = le (module Float_order) v

let has_headroom =
  each
    (match_shares ~ok_edge:(at_least 0.33)
       ~long_line:(all_of [ at_least 0.14; at_most 0.21 ])
       ~line_above:(float_equal 0.) ~beside:(float_equal 1.)
       ~below:(float_equal 1.))

(* Every share but the last as on the error. *)
let is_scrolling_stairs =
  each
    (match_shares ~ok_edge:(at_least 0.15) ~long_line:(at_least 0.08)
       ~line_above:(at_most 0.02) ~beside:(at_least 0.9) ~below:(at_most 0.1))

let stairs_shares fixtures =
  List.filter_map
    (fun (image, probes) ->
      if Filename.basename image = "silph-co-stairs.jpg" then
        Licence_in_use.shares (frame probes)
      else None)
    fixtures

let test_stairs _ =
  assert_that
    (stairs_shares captures @ stairs_shares shifted)
    (all_of [ size_is 10; is_scrolling_stairs ])

let test_limits _ =
  assert_that Licence_in_use.limits
    (match_limits ~ok_edge_min:(float_equal 0.15)
       ~long_line_min:(float_equal 0.08) ~long_line_max:(float_equal 0.35)
       ~line_above_max:(float_equal 0.02) ~beside_min:(float_equal 0.9)
       ~below_min:(float_equal 0.9))

let test_headroom _ =
  assert_that (suspended_shares captures) (all_of [ size_is 6; has_headroom ])

let test_headroom_shifted _ =
  assert_that (suspended_shares shifted) (all_of [ size_is 54; has_headroom ])

let test_no_probes _ =
  assert_that
    (Licence_in_use.shown (frame []))
    (equal_to ~printer:string_of_bool false)

let shown_tests label fixtures =
  List.map
    (fun (image, probes) ->
      label ^ image >:: fun _ ->
      assert_that
        (Licence_in_use.shown (frame probes))
        (equal_to ~printer:string_of_bool (is_suspended image)))
    fixtures

let () =
  run_test_tt_main
    ("licence_in_use"
    >::: [
           "the limits" >:: test_limits;
           "the error screen: headroom" >:: test_headroom;
           "the error screen shifted: headroom" >:: test_headroom_shifted;
           "Silph Co.'s stairs: light below the button" >:: test_stairs;
           "no probes: not shown" >:: test_no_probes;
         ]
         @ shown_tests "" captures
         @ shown_tests "shifted: " shifted)
