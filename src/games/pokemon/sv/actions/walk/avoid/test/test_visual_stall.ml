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

(* Each frame with whether the camera turns on it. *)
let after_seen frames =
  let judge (stall, _) (t_ms, camera_turns, bands) =
    Stall.judge stall ~t_ms ~camera_turns bands
  in
  snd (List.fold_left judge (Stall.create (), Stall.Moving) frames)

let after frames =
  after_seen (List.map (fun (t_ms, bands) -> (t_ms, false, bands)) frames)

(* What the same readings for 1.5 s say. *)
let held bands = after [ (0., bands); (800., bands); (1500., bands) ]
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
    after [ (0., still); (ms, Stall.unread); (1000., still) ]
  in
  assert_that (with_a_gap 590.) (is_verdict (Stall.Stalled 1000));
  assert_that (with_a_gap 610.) moving

(* Pressed on a rope fence in the cavern, friends walking through the right band:
   some of our own walk's readings. *)
let on_the_fence =
  let read t_ms (ls, lr) (rs, rr) =
    (t_ms, { Stall.left = band ls lr; right = band rs rr })
  in
  [
    read 27490. (0.001, 0.99) (0.007, 0.95);
    read 28080. (0.001, 1.) (0.007, 1.);
    read 28420. (0.001, 0.99) (0.007, 1.);
    read 28910. (0.004, 0.57) (0.055, 0.79);
    read 29120. (0.004, 0.52) (0.025, 0.88);
    read 29310. (0.005, 0.92) (0.009, 1.);
    read 29520. (0.001, 0.98) (0.006, 1.);
  ]

let one_band_is_enough _ =
  assert_that (after on_the_fence) (is_verdict (Stall.Stalled 2030));
  let sides (t_ms, { Stall.left; right }) =
    (t_ms, { Stall.left = right; right = left })
  in
  assert_that
    (after (List.map sides on_the_fence))
    (is_verdict (Stall.Stalled 2030))

let left_only speed response : Stall.bands =
  { left = band speed response; right = band 0.2 0.9 }

(* [bands] every 0.5 s from the start to [ms]. *)
let every_half_second ms bands =
  List.init ((ms / 500) + 1) (fun i -> (float_of_int (i * 500), bands))

let locked_by_itself _ =
  let locked ms = after (every_half_second ms (left_only 0.008 0.91)) in
  assert_that (locked 1500) moving;
  assert_that (locked 2000) (is_verdict (Stall.Stalled 2000));
  assert_that (after (every_half_second 4000 (left_only 0.009 0.95))) moving;
  assert_that (after (every_half_second 4000 (left_only 0.008 0.89))) moving

(* Unsure for up to a second it stays locked; moving once it does not. *)
let between_locked_readings _ =
  let locked = left_only 0.001 0.95 in
  let with_one_at ms bands =
    after
      [
        (0., locked);
        (1000., locked);
        (1500., bands);
        (1000. +. ms, locked);
        (3000., locked);
      ]
  in
  let unsure = left_only 0.02 0.3 in
  assert_that (with_one_at 1000. unsure) (is_verdict (Stall.Stalled 3000));
  assert_that (with_one_at 1010. unsure) moving;
  assert_that (with_one_at 1000. (left_only 0.023 0.3)) moving

(* Not on a frame where that band itself is unsure. *)
let locked_on_the_frame_itself _ =
  let until = every_half_second 2500 (left_only 0.001 0.95) in
  assert_that (after (until @ [ (2700., left_only 0.02 0.3) ])) moving

(* The right band's readings while running over smooth grass by the entrance. The
   times and the left band are made up. *)
let running_over_smooth_grass _ =
  let read (speed, response) : Stall.bands =
    { left = band 0.019 0.5; right = band speed response }
  in
  [
    (0.011, 0.86);
    (0.011, 0.85);
    (0.01, 0.89);
    (0.009, 0.95);
    (0.009, 0.93);
    (0.009, 0.94);
    (0.007, 0.92);
    (0.01, 0.91);
  ]
  |> List.mapi (fun i r -> (float_of_int (i * 400), read r))
  |> fun frames -> assert_that (after frames) moving

(* One band locked from the start, the other still only later. *)
let as_long_as_the_first_band _ =
  let locked = every_half_second 2000 (left_only 0.001 0.95) in
  let both = both (band 0.001 0.95) in
  let later = List.map (fun ms -> (ms, both)) [ 2500.; 3000.; 3500. ] in
  assert_that (after (locked @ later)) (is_verdict (Stall.Stalled 3500))

let unread_at t_ms = (t_ms, Stall.unread)

(* On the frame itself nothing is known; the stall goes on after it. *)
let not_stalled_while_not_read _ =
  let until_unread =
    [ (0., still); (800., still); (1500., still); unread_at 1600. ]
  in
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

(* {1 While the camera turns} *)

let sweeps = both (band 0.05 0.9)
let camera_still t_ms = (t_ms, false, still)
let camera_turning t_ms = (t_ms, true, sweeps)

(* Pinned at a boulder while the way led flips by 3 degrees: of each 800 ms the
   camera turns for some 500, and the sticks' first result tells nothing. *)
let pinned_while_the_way_flips _ =
  let flip t_ms =
    [
      camera_still t_ms;
      (t_ms +. 200., true, Stall.unread);
      camera_turning (t_ms +. 400.);
      camera_turning (t_ms +. 600.);
    ]
  in
  let frames = flip 0. @ flip 800. @ [ camera_still 1600. ] in
  assert_that (after_seen frames) (is_verdict (Stall.Stalled 1600))

(* On the frame itself nothing is known, still as the ground may read. *)
let not_stalled_while_it_turns _ =
  let frames = List.map camera_still [ 0.; 800.; 1500. ] in
  assert_that (after_seen (frames @ [ (1600., true, still) ])) moving

(* Walk 6 of ours by legs from Station 2: pinned from 61 s on, the camera
   swinging. Every frame with a reading, with both bands' speed and response. *)
let pinned_while_the_camera_swings =
  [
    (82090., (0.0012, 0.99), (0.0072, 0.99));
    (82300., (0.0145, 0.39), (0.1574, 0.23));
    (82490., (0.0299, 0.79), (0.0134, 0.73));
    (82690., (0.0015, 0.96), (0.0068, 1.00));
    (82890., (0.0003, 0.99), (0.0073, 1.00));
    (83160., (0.0001, 1.00), (0.0072, 1.00));
  ]

let in_the_pocket ~camera_turns frames =
  after_seen
    (List.map
       (fun (t_ms, (l, l_sure), (r, r_sure)) ->
         ( t_ms,
           camera_turns,
           { Stall.left = band l l_sure; right = band r r_sure } ))
       frames)

(* Locked on four frames over 1.07 s, whether or not the camera is taken to
   turn; less than a second of them is too little. *)
let locked_now_and_then _ =
  let all = pinned_while_the_camera_swings in
  List.iter
    (fun camera_turns ->
      assert_that
        (in_the_pocket ~camera_turns all)
        (is_verdict (Stall.Stalled 1070));
      assert_that
        (in_the_pocket ~camera_turns (List.filteri (fun i _ -> i < 5) all))
        moving)
    [ false; true ]

(* Each locked frame within a second of the one before, or once a little more. *)
let locked_too_long_ago _ =
  let locked = both (band 0.0003 0.99)
  and moving_ground = both (band 0.2 0.2) in
  let last_at ms =
    after
      [
        (0., locked);
        (500., moving_ground);
        (900., locked);
        (1400., moving_ground);
        (ms, locked);
      ]
  in
  assert_that (last_at 1900.) (is_verdict (Stall.Stalled 1900));
  assert_that (last_at 1910.) moving

let counted_anew _ =
  let locked = both (band 0.0003 0.99)
  and moving_ground = both (band 0.2 0.2) in
  let judge stall (t_ms, bands) =
    fst (Stall.judge stall ~t_ms ~camera_turns:false bands)
  in
  let before =
    List.fold_left judge (Stall.create ())
      [ (0., locked); (500., locked); (900., moving_ground) ]
  in
  let then_locked stall =
    snd (Stall.judge stall ~t_ms:1100. ~camera_turns:false locked)
  in
  assert_that (then_locked before) (is_verdict (Stall.Stalled 1100));
  assert_that (then_locked (Stall.count_anew before)) moving

let a_long_turn_starts_over _ =
  let turned until_ms =
    let ms = List.init 8 (fun i -> float_of_int (i + 1) *. 100.) in
    after_seen
      ((camera_still 0. :: List.map camera_turning ms)
      @ [ camera_turning until_ms; camera_still (until_ms +. 100.) ])
  in
  assert_that (turned 900.) (is_verdict (Stall.Stalled 1000));
  assert_that (turned 910.) moving

(* A frame not read, right after the turn, is as soon after one that was. *)
let unread_after_a_turn _ =
  let turn = List.map camera_turning [ 300.; 600.; 800. ] in
  let frames = (camera_still 0. :: turn) @ [ (900., false, Stall.unread) ] in
  assert_that
    (after_seen (frames @ [ camera_still 1000. ]))
    (is_verdict (Stall.Stalled 1000))

(* Frames not read tell no more than the turn does, before it or after it. *)
let unread_frames_do_not_lengthen_it _ =
  let not_read t_ms = (t_ms, false, Stall.unread) in
  let with_between frames =
    after_seen ((camera_still 0. :: frames) @ [ camera_still 1600. ])
  in
  assert_that
    (with_between [ camera_turning 400.; not_read 700.; camera_turning 1050. ])
    moving;
  assert_that
    (with_between [ camera_turning 500.; camera_turning 1000.; not_read 1500. ])
    moving

(* Running over grass, the camera's turn before it, is no stall. *)
let runs_after_a_turn _ =
  let runs = (700., false, both (band 0.2 0.8)) in
  let frames = [ camera_still 0.; camera_turning 500.; runs ] in
  assert_that (after_seen (frames @ [ camera_still 1100. ])) moving

let one_band_through_a_turn _ =
  let locked t_ms =
    (t_ms, false, { Stall.left = band 0.001 0.95; right = band 0.2 0.9 })
  in
  let frames = [ locked 0.; locked 800.; camera_turning 1000. ] in
  assert_that
    (after_seen (frames @ [ locked 1500.; locked 2000. ]))
    (is_verdict (Stall.Stalled 2000))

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
           "one band is enough" >:: one_band_is_enough;
           "locked by itself" >:: locked_by_itself;
           "between locked readings" >:: between_locked_readings;
           "locked on the frame itself" >:: locked_on_the_frame_itself;
           "as long as the first band" >:: as_long_as_the_first_band;
           "running over smooth grass" >:: running_over_smooth_grass;
           "a moment without a reading" >:: a_moment_without_a_reading;
           "not stalled while not read" >:: not_stalled_while_not_read;
           "a moment late in a stall" >:: a_moment_late_in_a_stall;
           "long without a reading" >:: long_without_a_reading;
           "pinned while the way flips" >:: pinned_while_the_way_flips;
           "not stalled while it turns" >:: not_stalled_while_it_turns;
           "locked now and then" >:: locked_now_and_then;
           "locked too long ago" >:: locked_too_long_ago;
           "counted anew" >:: counted_anew;
           "a long turn starts over" >:: a_long_turn_starts_over;
           "unread after a turn" >:: unread_after_a_turn;
           "unread frames do not lengthen it"
           >:: unread_frames_do_not_lengthen_it;
           "runs after a turn" >:: runs_after_a_turn;
           "one band through a turn" >:: one_band_through_a_turn;
           "in words" >:: in_words;
         ])
