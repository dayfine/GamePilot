(* Sv_avoid.Visual_stall: whether the ground left and right of the player stands
   still. Speeds are in pictures a second. *)
open OUnit2
open Matchers
module Stall = Sv_avoid.Visual_stall

let band speed_per_s response = Some { Stall.speed_per_s; response }
let both band : Stall.bands = { left = band; right = band }
let still = both (band 0.01 0.8)

let is_verdict =
  equal_to ~printer:(function
    | Stall.Moving -> "moving"
    | Stalled ms -> Printf.sprintf "stalled %d ms" ms)

let after frames =
  let judge (stall, _) (t_ms, bands) = Stall.judge stall ~t_ms bands in
  snd (List.fold_left judge (Stall.create (), Stall.Moving) frames)

(* What the same readings for 1.5 s say. *)
let held bands = after [ (0., bands); (1500., bands) ]
let stalled = is_verdict (Stall.Stalled 1500)
let moving = is_verdict Stall.Moving

let still_for_a_second _ =
  assert_that (after [ (1000., still) ]) moving;
  assert_that (after [ (1000., still); (1990., still) ]) moving;
  assert_that
    (after [ (1000., still); (2000., still) ])
    (is_verdict (Stall.Stalled 1000))

let motion_starts_over _ =
  let running = both (band 0.2 0.8) in
  let until_running = [ (100., still); (600., still); (700., running) ] in
  assert_that (after (until_running @ [ (1200., still) ])) moving;
  assert_that
    (after (until_running @ [ (1200., still); (2200., still) ]))
    (is_verdict (Stall.Stalled 1000))

let slow_enough _ =
  assert_that (held (both (band 0.021 0.8))) stalled;
  assert_that (held (both (band 0.023 0.8))) moving

(* Each band matched at 0.6 or better, and one of them at 0.65. *)
let sure_enough _ =
  let at left right : Stall.bands =
    { left = band 0.01 left; right = band 0.01 right }
  in
  assert_that (held (at 0.61 0.66)) stalled;
  assert_that (held (at 0.66 0.61)) stalled;
  assert_that (held (at 0.64 0.64)) moving;
  assert_that (held (at 0.59 0.9)) moving;
  assert_that (held (at 0.9 0.59)) moving

let both_stand_still _ =
  let still = band 0.01 0.9 and running = band 0.2 0.9 in
  assert_that (held { left = still; right = running }) moving;
  assert_that (held { left = running; right = still }) moving

let one_band_alone _ =
  let alone band =
    [ held { left = band; right = None }; held { left = None; right = band } ]
  in
  assert_that (alone (band 0.01 0.66)) (each stalled);
  assert_that (alone (band 0.01 0.64)) (each moving);
  assert_that (alone (band 0.2 0.66)) (each moving)

(* Read on our own console walks while running: smooth sunlit grass, a gap
   between trees, and dark grass with a friend's subtitles over the left band. *)
let running_over_grass _ =
  let read left right = held { left; right } in
  assert_that (read (band 0.0125 0.55) (band 0.015 0.47)) moving;
  assert_that (read (band 0.012 0.74) (band 0.025 0.34)) moving;
  assert_that (read (band 0.0005 0.95) (band 0.001 0.57)) moving

(* New sticks start the probes anew: the first pictures have no reading. *)
let a_moment_without_a_reading _ =
  let with_a_gap ms =
    after [ (0., still); (ms, Stall.unread); (1200., still) ]
  in
  assert_that (with_a_gap 590.) (is_verdict (Stall.Stalled 1200));
  assert_that (with_a_gap 610.) moving

let unread_at t_ms = (t_ms, Stall.unread)

(* On the frame itself nothing is known; the stall goes on after it. *)
let not_stalled_while_not_read _ =
  let until_unread = [ (0., still); (1500., still); unread_at 1600. ] in
  assert_that (after until_unread) moving;
  assert_that
    (after (until_unread @ [ (1700., still) ]))
    (is_verdict (Stall.Stalled 1700))

(* The 0.6 s count from the last reading, not from the stall's start. *)
let a_moment_late_in_a_stall _ =
  assert_that
    (after
       [
         (0., still);
         (700., still);
         (1000., still);
         unread_at 1400.;
         (1600., still);
       ])
    (is_verdict (Stall.Stalled 1600))

(* Many frames without a reading do not add up to a longer moment. *)
let long_without_a_reading _ =
  let unread =
    List.init 20 (fun i -> unread_at (float_of_int (i + 1) *. 100.))
  in
  assert_that (after (((0., still) :: unread) @ [ (2100., still) ])) moving

let in_words _ =
  assert_that
    (Stall.text { left = band 0.0123 0.8; right = None })
    (equal_to ~printer:Fun.id
       "ground left 0.0123 pictures/s at 0.80, right not read")

let () =
  run_test_tt_main
    ("Sv_avoid.Visual_stall"
    >::: [
           "still for a second" >:: still_for_a_second;
           "motion starts over" >:: motion_starts_over;
           "slow enough" >:: slow_enough;
           "sure enough" >:: sure_enough;
           "both stand still" >:: both_stand_still;
           "one band alone" >:: one_band_alone;
           "running over grass" >:: running_over_grass;
           "a moment without a reading" >:: a_moment_without_a_reading;
           "not stalled while not read" >:: not_stalled_while_not_read;
           "a moment late in a stall" >:: a_moment_late_in_a_stall;
           "long without a reading" >:: long_without_a_reading;
           "in words" >:: in_words;
         ])
