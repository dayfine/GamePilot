(* A walk whose source wishes the camera tilted while a stretch runs, played
   through the live race on a scripted daemon ({!Scripted_meadow}): the rest of
   the stretch goes on with the tilt in it, and a dodge as well. *)

open OUnit2
open Matchers
open Scripted_meadow
module Source = Scripted_source
module Sticks = Sv_ways.Path_sticks

(* Up by 4 degrees, once, at the first picture from this time on. *)
let once_from ms =
  let wished = ref false in
  fun (asked : Source.asked) ~start_ms:_ : Sticks.camera_wish ->
    if !wished || asked.t_ms < ms then As_it_is
    else (
      wished := true;
      Tilt { by = -4.; from = Sv_place.Walk_estimate.lowered_tilt })

let runs ?others ?swap_ms ~tilt_from_ms () =
  let tilt = Sv_place.Walk_estimate.lowered_tilt in
  let m =
    make ?others ?swap_ms ~tilt (fun m ->
        if m.world.t_ms >= 9_000. then m.talk <- true)
  in
  let nothing _ = Source.Nothing_new in
  assert_that
    (asks_its_way ~camera:(once_from tilt_from_ms) m nothing [ ahead 12_000 ])
    is_ok;
  assert_that (let_go_ms m) is_empty;
  let up = List.filter (fun p -> snd p.right > 0.) m.played in
  let at = List.sort Float.compare (List.map (fun p -> p.at_ms) up) in
  assert_that (List.hd at)
    (all_of [ above (tilt_from_ms +. 50.); below (tilt_from_ms +. 400.) ]);
  m

let test_the_stretch_goes_on _ =
  let m = runs ~tilt_from_ms:3_000. () in
  let tilted = Sv_place.Walk_estimate.lowered_tilt -. m.world.camera.tilt in
  assert_that tilted (float_equal ~epsilon:1. 4.);
  assert_that m.world.player.y (all_of [ above 8.8; below 10.5 ]);
  assert_that m.world.player.x (float_equal ~epsilon:0.05 0.)

(* Before the dodge, at its start and in the middle of it. A turn right after
   cuts the tilt short: the dodge does not wait for it. A tilt asked for right
   after a turn waits out the turn's swap, 350 ms of its sticks and its own swap:
   up to 670 ms on a console, more than the 400 ms held to here. *)
let quick_swap_ms = 60

let test_it_dodges_all_the_same _ =
  let untilted =
    let m =
      make
        ~others:[ attacker () ]
        ~swap_ms:quick_swap_ms ~tilt:Sv_place.Walk_estimate.lowered_tilt
        (fun m -> if m.world.t_ms >= 9_000. then m.talk <- true)
    in
    assert_that
      (asks_its_way m (fun _ -> Source.Nothing_new) [ ahead 12_000 ])
      is_ok;
    m.nearest
  in
  List.iter
    (fun tilt_from_ms ->
      let m =
        runs ~others:[ attacker () ] ~swap_ms:quick_swap_ms ~tilt_from_ms ()
      in
      assert_that m.nearest (above (untilted -. 0.05)))
    [ 1_000.; 1_600.; 2_000.; 2_500.; 3_500. ]

let () =
  run_test_tt_main
    ("tilts on the run"
    >::: [
           "the stretch goes on" >:: test_the_stretch_goes_on;
           "it dodges all the same" >:: test_it_dodges_all_the_same;
         ])
