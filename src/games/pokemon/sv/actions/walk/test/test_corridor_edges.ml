(* Synthetic Corridor_surface.reading inputs testing Sv_walk.Corridor_edges:
   open corridors emit no walls, a dropped side sector while another is open
   becomes a Wall obstacle, and all-dark frames emit no false walls. *)
open OUnit2
open Matchers
module Ce = Sv_walk.Corridor_edges
module Es = Sv_walk.Edge_sectors
module Cs = Sv_readers.Corridor_surface

let show_what = function
  | Es.Open -> "Open"
  | Es.Drop -> "Drop"
  | Es.Wall -> "Wall"

let make_fb f : Sv_readers.Gray_pgm.t =
  let width = 160 and height = 40 in
  let buf = Bytes.create (width * height) in
  for y = 0 to height - 1 do
    for x = 0 to width - 1 do
      Bytes.set buf ((y * width) + x) (Char.chr (f x y))
    done
  done;
  { width; height; pixels = Bytes.unsafe_to_string buf }

let test_all_open _ =
  let r = { Cs.left = 0.6; centre = 0.7; right = 0.5 } in
  let e = Ce.edge_sectors r in
  assert_that e.left.what (equal_to ~printer:show_what Es.Open);
  assert_that e.centre.what (equal_to ~printer:show_what Es.Open);
  assert_that e.right.what (equal_to ~printer:show_what Es.Open);
  assert_that (List.length (Ce.rocks r)) (equal_to ~printer:string_of_int 0)

let test_right_wall_detected _ =
  let r = { Cs.left = 0.65; centre = 0.55; right = 0.05 } in
  let e = Ce.edge_sectors r in
  assert_that e.left.what (equal_to ~printer:show_what Es.Open);
  assert_that e.centre.what (equal_to ~printer:show_what Es.Open);
  assert_that e.right.what (equal_to ~printer:show_what Es.Wall);
  assert_that (Ce.rocks r <> []) (equal_to ~printer:string_of_bool true)

let test_all_dark_ignored _ =
  let r = { Cs.left = 0.0; centre = 0.0; right = 0.0 } in
  assert_that (List.length (Ce.rocks r)) (equal_to ~printer:string_of_int 0)

let test_centre_deadband_and_proportional _ =
  let st, deg0 =
    Ce.centre_step Ce.empty_centre
      { Cs.left = 0.41; centre = 0.64; right = 0.43 }
  in
  assert_that deg0 (equal_to ~printer:string_of_float 0.);
  assert_that (Ce.centre_camera_tap st) is_none;
  let _, deg_asym =
    Ce.centre_step Ce.empty_centre
      { Cs.left = 0.26; centre = 0.34; right = 0.43 }
  in
  assert_that deg_asym (equal_to ~printer:string_of_float 5.)

let test_centre_ema_and_camera_tap_budget _ =
  let st, deg1 =
    Ce.centre_step Ce.empty_centre
      { Cs.left = 0.05; centre = 0.50; right = 0.55 }
  in
  assert_that deg1 (gt (module Float_ord) 0.);
  assert_that deg1 (le (module Float_ord) 25.);
  let rec drain s n =
    match Ce.centre_camera_tap s with
    | Some (next_s, _) -> drain next_s (n + 1)
    | None -> n
  in
  assert_that (drain st 0) (equal_to ~printer:string_of_int 4);
  let _, deg2 =
    Ce.centre_step st { Cs.left = 0.55; centre = 0.50; right = 0.05 }
  in
  assert_that (Float.abs deg2) (le (module Float_ord) 10.)

let test_clamp_away_from_wall _ =
  let left_wall = { Cs.left = 0.20; centre = 0.40; right = 0.55 } in
  assert_that
    (Ce.clamp_away_from_wall left_wall (-70.))
    (equal_to ~printer:string_of_float 0.);
  assert_that
    (Ce.clamp_away_from_wall left_wall 75.)
    (equal_to ~printer:string_of_float 45.);
  assert_that
    (Ce.clamp_away_from_wall left_wall 30.)
    (equal_to ~printer:string_of_float 30.)

let test_far_band_open_side_and_mad _ =
  let fb = make_fb (fun x _ -> if x < 55 then 40 else 170) in
  assert_that (Ce.far_band_open_side fb) (equal_to ~printer:string_of_float 1.);
  let a = make_fb (fun _ _ -> 100) in
  let b = make_fb (fun _ _ -> 101) in
  let c = make_fb (fun _ _ -> 120) in
  assert_that (Ce.far_band_mad a b) (lt (module Float_ord) 1.5);
  assert_that (Ce.far_band_mad a c) (gt (module Float_ord) 15.)

let check_stall_sequence ?surface () =
  let fb = make_fb (fun x _ -> if x < 55 then 40 else 160) in
  let meas t_ms : Effects.measurements =
    {
      seq = 1;
      t_ms;
      probes =
        [
          ( "sv.far_band",
            Wire.Gray_pixels
              { width = fb.width; height = fb.height; pixels = fb.pixels } );
        ];
    }
  in
  let st = Sv_walk.Live_corridor.create () in
  let step t = Sv_walk.Live_corridor.check_stall st ?surface ~t_ms:t (meas t) in
  assert_that (step 0.) is_none;
  assert_that (step 1000.) is_none;
  assert_that (step 2000.)
    (is_some_and
       (matching ~msg:"escape"
          (function
            | Sv_walk.Live_corridor.Escape (held, dir) -> Some (held, dir)
            | _ -> None)
          (matching ~msg:"held and dir"
             (fun (held, dir) -> if dir = 1. then Some held else None)
             (ge (module Int_ord) 1900))));
  assert_that (step 4000.) is_none;
  assert_that (step 5000.) is_none;
  assert_that (step 6000.)
    (is_some_and
       (matching ~msg:"abort"
          (function Sv_walk.Live_corridor.Abort held -> Some held | _ -> None)
          (ge (module Int_ord) 1900)))

let test_stall_escape_then_abort_with_surface _ =
  check_stall_sequence ~surface:Cs.Cave_stone ()

let test_stall_escape_then_abort_no_surface _ = check_stall_sequence ()

(* Regression for testing-19/22: stall escape sidesteps with left stick only so
   the route's camera heading is never rotated permanently off-axis. *)
let test_escape_commands_preserve_camera_heading _ =
  List.iter
    (fun dir ->
      let cmds = Sv_walk.Live_corridor.escape_commands dir in
      assert_bool "non-empty escape commands" (cmds <> []);
      let turns_camera =
        List.exists
          (function
            | Wire.Press { right_stick = Some _; _ } -> true | _ -> false)
          cmds
      in
      assert_bool "escape must not rotate camera" (not turns_camera))
    [ -1.; 1. ]

let () =
  run_test_tt_main
    ("Corridor_edges"
    >::: [
           "all_open" >:: test_all_open;
           "right_wall_detected" >:: test_right_wall_detected;
           "all_dark_ignored" >:: test_all_dark_ignored;
           "centre_deadband_and_proportional"
           >:: test_centre_deadband_and_proportional;
           "centre_ema_and_camera_tap_budget"
           >:: test_centre_ema_and_camera_tap_budget;
           "clamp_away_from_wall" >:: test_clamp_away_from_wall;
           "far_band_open_side_and_mad" >:: test_far_band_open_side_and_mad;
           "stall_escape_then_abort_with_surface"
           >:: test_stall_escape_then_abort_with_surface;
           "stall_escape_then_abort_no_surface"
           >:: test_stall_escape_then_abort_no_surface;
           "escape_commands_preserve_camera_heading"
           >:: test_escape_commands_preserve_camera_heading;
         ])
