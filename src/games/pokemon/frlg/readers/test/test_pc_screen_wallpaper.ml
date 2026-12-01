(* Pc_screen on a box with a light wallpaper: the lavender of the box after
   box A on console B (pink stars, 2026-11-30) read as the white of a YES/NO
   and stopped a withdraw's box change. The popups' white is pure white; the
   reader keeps a margin either side (sum 685: 605 for the wallpaper, 765 for
   white). *)

open OUnit2
open Matchers
open Frlg_readers

type screen = Pc_screen.screen =
  | Overworld
  | Text
  | Pc_list
  | Storage_menu
  | Party_panel
  | Box_grid
  | Mon_menu
  | Box_chooser
  | Yes_no
  | Other
[@@deriving show]

let rgb r g b : Wire.rgb = { r; g; b }
let stats id mean stddev = (id, Wire.Color_stats { mean; stddev })
let flat = rgb 0.7 0.5 0.6

(* The console's box screen, with [popup] where a YES/NO would be. *)
let box ~popup : Effects.measurements =
  {
    seq = 0;
    t_ms = 0.;
    probes =
      [
        stats "pc.game" (rgb 176.97 168.56 197.8) (rgb 47.07 49.86 52.93);
        stats "pc.data_panel" (rgb 149.59 152.45 179.9) (rgb 16.24 16.08 15.63);
        stats "pc.mon_menu" (rgb 198.5 174.86 226.83) (rgb 12.28 9.7 17.19);
        stats "pc.yes_no" popup flat;
        stats "pc.chooser" (rgb 200. 176. 229.) (rgb 0.11 0.04 0.09);
        stats "pc.party_panel" (rgb 200. 176. 229.) (rgb 0.11 0.04 0.09);
      ];
  }

let screen_of popup = (Pc_screen.read (box ~popup)).screen
let screen_is s = equal_to ~printer:show_screen s

let tests =
  [
    ( "the lavender wallpaper: the box grid" >:: fun _ ->
      assert_that (screen_of (rgb 200.11 176.01 229.05)) (screen_is Box_grid) );
    ( "the wallpaper 25 brighter on each channel: still the box grid"
    >:: fun _ ->
      assert_that (screen_of (rgb 225. 201. 254.)) (screen_is Box_grid) );
    ( "white: YES/NO" >:: fun _ ->
      assert_that (screen_of (rgb 255. 255. 255.)) (screen_is Yes_no) );
    ( "white 25 darker on each channel: still YES/NO" >:: fun _ ->
      assert_that (screen_of (rgb 230. 230. 230.)) (screen_is Yes_no) );
  ]

let () = run_test_tt_main ("pc screen wallpaper" >::: tests)
