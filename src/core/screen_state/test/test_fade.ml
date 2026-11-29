(* The fade a color_stats result shows. Ported from the fork's
   ScreenEvents_Tests (test_fade_of_screen): there each screen is a
   checkerboard of two colours, here its mean and stddev per channel. *)

open OUnit2
open Matchers
open Screen_state

(* A checkerboard of two greys [a] and [b], as color_stats sees it. *)
let checkerboard a b =
  let grey v : Wire.rgb = { r = v; g = v; b = v } in
  Fade.of_color_stats
    ~mean:(grey ((a +. b) /. 2.))
    ~stddev:(grey (Float.abs (a -. b) /. 2.))

let case name (a, b) expected =
  name >:: fun _ ->
  assert_that (checkerboard a b)
    (equal_to ~printer:Fade.name ~msg:name expected)

let () =
  run_test_tt_main
    ("Fade.of_color_stats"
    >::: [
           case "black" (0., 0.) Fade.Black;
           case "a cave mouth's dim fade (60 a channel)" (60., 60.) Fade.Black;
           case "white" (255., 255.) Fade.White;
           case "grey, neither" (120., 120.) Fade.No_fade;
           case "a dark textured floor" (16., 80.) Fade.No_fade;
           ( "each fade's name, for the log" >:: fun _ ->
             assert_that
               (List.map Fade.name [ Fade.Black; Fade.White; Fade.No_fade ])
               (equal_to ~printer:[%show: string list] ~msg:"names"
                  [ "black fade"; "white fade"; "no fade" ]) );
         ])
