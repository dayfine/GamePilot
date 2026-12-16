(* Unit tests for Bdsp_readers.Menu_detector.
   Fakes stand in for daemon color_stats probe measurements: synthetic white
   stripes, highlighted/non-white stripes simulating a selected X-menu tile
   border (e.g. Town Map), and central cross stddev values. *)

open OUnit2
open Matchers
module MD = Bdsp_readers.Menu_detector

let cs (r, g, b) (sr, sg, sb) =
  Wire.Color_stats
    { mean = { Wire.r; g; b }; stddev = { Wire.r = sr; g = sg; b = sb } }

let white_stripe = cs (245., 245., 245.) (2., 2., 2.)
let highlight_stripe = cs (215., 110., 95.) (25., 25., 25.)
let overworld_stripe = cs (90., 140., 80.) (30., 35., 25.)
let busy_cross = cs (160., 150., 145.) (45., 40., 35.)
let flat_white_cross = cs (250., 250., 250.) (2., 2., 2.)
let stripe_id idx = Printf.sprintf "bdsp_menu_l%d" idx

let frame ~stripes ?cross () : Effects.measurements =
  let cross_probe =
    match cross with Some v -> [ ("bdsp_menu_cross", v) ] | None -> []
  in
  { Wire.seq = 1; t_ms = 100.; probes = cross_probe @ stripes }

let is_bool = equal_to ~printer:string_of_bool

let all_five_stripes_white _ =
  let stripes = List.init 5 (fun i -> (stripe_id i, white_stripe)) in
  assert_that (MD.shown (frame ~stripes ~cross:busy_cross ())) (is_bool true)

let one_stripe_overlapped_by_selected_tile _ =
  for overlapped = 0 to 4 do
    let stripes =
      List.init 5 (fun i ->
          let v = if i = overlapped then highlight_stripe else white_stripe in
          (stripe_id i, v))
    in
    assert_that
      (MD.shown (frame ~stripes ~cross:busy_cross ()))
      (equal_to
         ~msg:(Printf.sprintf "stripe %d overlapped" overlapped)
         ~printer:string_of_bool true)
  done

let two_adjacent_stripes_overlapped_by_interior_tile _ =
  let stripes =
    List.init 5 (fun i ->
        let v = if i = 1 || i = 2 then highlight_stripe else white_stripe in
        (stripe_id i, v))
  in
  assert_that (MD.shown (frame ~stripes ~cross:busy_cross ())) (is_bool true)

let rejects_only_two_white_stripes _ =
  let stripes =
    List.init 5 (fun i ->
        let v = if i < 2 then white_stripe else overworld_stripe in
        (stripe_id i, v))
  in
  assert_that (MD.shown (frame ~stripes ~cross:busy_cross ())) (is_bool false)

let rejects_overworld_frame _ =
  let stripes = List.init 5 (fun i -> (stripe_id i, overworld_stripe)) in
  assert_that (MD.shown (frame ~stripes ~cross:busy_cross ())) (is_bool false)

let rejects_white_fade _ =
  let stripes = List.init 5 (fun i -> (stripe_id i, white_stripe)) in
  assert_that
    (MD.shown (frame ~stripes ~cross:flat_white_cross ()))
    (is_bool false)

let rejects_missing_cross _ =
  let stripes = List.init 5 (fun i -> (stripe_id i, white_stripe)) in
  assert_that (MD.shown (frame ~stripes ())) (is_bool false)

let rejects_missing_stripes _ =
  let stripes = List.init 2 (fun i -> (stripe_id i, white_stripe)) in
  assert_that (MD.shown (frame ~stripes ~cross:busy_cross ())) (is_bool false)

let () =
  run_test_tt_main
    ("menu_detector"
    >::: [
           "all five stripes white" >:: all_five_stripes_white;
           "one stripe overlapped by selected tile"
           >:: one_stripe_overlapped_by_selected_tile;
           "two adjacent stripes overlapped by interior tile"
           >:: two_adjacent_stripes_overlapped_by_interior_tile;
           "rejects only two white stripes" >:: rejects_only_two_white_stripes;
           "rejects overworld frame" >:: rejects_overworld_frame;
           "rejects white fade" >:: rejects_white_fade;
           "rejects missing cross" >:: rejects_missing_cross;
           "rejects missing stripes" >:: rejects_missing_stripes;
         ])
