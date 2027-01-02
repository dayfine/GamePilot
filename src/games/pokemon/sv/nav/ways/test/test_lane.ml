(* Sv_ways.Lane: where the open way between a leg's two sides leads. *)
open OUnit2
open Matchers
open Made_up_legs
module Lane = Sv_ways.Lane
module Ways = Sv_ground_shape.Ways_ahead

let to_the_river =
  leg ~left:River ~right:Wall (On_ground { ground = Bare; after = Some Grass })

let sides ?wall ?river () : Shown.t =
  { nothing with walls = { on_left = None; on_right = wall }; riverbed = river }

(* With the ground ahead: clear, but for these turns. *)
let on_ground ?(blocked = fun _ -> false) ?(drop = fun _ -> false) picture :
    Shown.t =
  let way i : Ways.way =
    let turn = (float_of_int i *. 5.) -. 60. in
    if drop turn then { turn; found = Drop; at = 0.9 }
    else if blocked turn then { turn; found = Blocked; at = 0.8 }
    else { turn; found = Clear; at = 3.5 }
  in
  let near : Shown.near =
    { at_ms = 0.; camera = 0.; ways = List.init 25 way; grass = 1. }
  in
  { picture with near = Some near }

(* Pictures 200 ms apart from this time on, following the leg at each. *)
let following ?(from_ms = 0.) ?(lead = 0.) lane pictures =
  let look lane picture =
    Lane.follow (Lane.look lane picture) to_the_river ~lead
  in
  List.concat_map (fun (n, picture) -> List.init n (fun _ -> picture)) pictures
  |> List.mapi (fun i -> shown_at (from_ms +. (200. *. float_of_int i)))
  |> List.fold_left look lane

let leads ?(within = 0.1) heading =
  is_some_and (float_equal ~epsilon:within heading)

let after ?lead pictures = Lane.heading (following ?lead Lane.start pictures)

let test_nothing_to_follow_leads_as_the_leg _ =
  assert_that (Lane.heading Lane.start) is_none;
  assert_that (after ~lead:70. [ (5, nothing) ]) (leads 70.);
  assert_that
    (Lane.heading (Lane.leave (following Lane.start [ (5, nothing) ])))
    is_none

let test_along_the_wall_while_the_sides_run_together _ =
  let together = sides ~wall:10. ~river:(-6.) () in
  assert_that (after [ (5, together) ]) (leads 10.);
  assert_that (after ~lead:40. [ (2, together) ]) (leads 40.)

let test_along_the_river_once_the_sides_part _ =
  let parted = sides ~wall:36. ~river:(-6.) () in
  assert_that (after [ (5, parted) ]) (leads (-6.));
  assert_that (after [ (5, sides ~river:(-20.) ()) ]) (leads (-20.))

(* Rocks close by on the river's bank do not turn the player from it. *)
let test_the_banks_rocks_do_not_pull_from_the_river _ =
  let bank = on_ground ~blocked:(fun turn -> turn < 10.) in
  assert_that (after [ (9, bank (sides ~river:(-6.) ())) ]) (leads (-6.))

let test_away_from_what_stands_near _ =
  let beside_a_rock blocked =
    after [ (5, on_ground ~blocked (sides ~wall:5. ~river:0. ())) ]
  in
  assert_that (beside_a_rock (fun _ -> false)) (leads ~within:3. 5.);
  assert_that
    (beside_a_rock (fun turn -> turn < 0.))
    (is_some_and (gt (module Float_ord) 10.));
  assert_that
    (beside_a_rock (fun turn -> turn > 5.))
    (is_some_and (lt (module Float_ord) (-5.)))

(* The turn away from a rock is no reason to turn further. *)
let test_a_turn_aside_does_not_add_up _ =
  let rock = on_ground ~blocked:(fun turn -> turn < 0.) nothing in
  let first = after [ (3, rock) ] and later = after [ (60, rock) ] in
  assert_that first (is_some_and (gt (module Float_ord) 10.));
  assert_that later (leads ~within:0.5 (Option.get first))

(* No wall stands near, though one was read ahead: the player strayed. *)
let strayed = on_ground (sides ~wall:(-3.) ~river:(-9.) ())

let test_back_to_a_wall_strayed_from _ =
  assert_that (after [ (9, strayed) ]) (is_some_and (gt (module Float_ord) 5.))

(* The river alone for this long, then both sides again. *)
let after_the_river_led pictures =
  following Lane.start
    [ (pictures, on_ground (sides ~river:(-6.) ())); (15, strayed) ]

let test_not_to_the_wall_once_the_way_has_opened _ =
  let led pictures = Lane.heading (after_the_river_led pictures) in
  assert_that (led 14) (is_some_and (gt (module Float_ord) 5.));
  assert_that (led 17) (leads ~within:3. (-3.))

(* The river leads for a second, a landmark for four, then the river again. *)
let test_time_led_by_a_landmark_opens_no_way _ =
  let river = on_ground (sides ~river:(-6.) ()) in
  let lane = Lane.leave (following Lane.start [ (5, river) ]) in
  let lane = following ~from_ms:5_000. lane [ (3, river); (15, strayed) ] in
  assert_that (Lane.heading lane) (is_some_and (gt (module Float_ord) 5.))

let test_the_next_leg_is_not_open_yet _ =
  let lane = Lane.begin_leg (after_the_river_led 17) in
  assert_that (Lane.heading lane) is_none;
  assert_that
    (Lane.heading (following ~from_ms:6_400. lane [ (9, strayed) ]))
    (is_some_and (gt (module Float_ord) 5.))

let test_sides_seen_while_turning_are_not_the_legs _ =
  let seen = following Lane.start [ (5, sides ~river:(-20.) ()) ] in
  let next = Lane.follow (Lane.turning (Lane.begin_leg seen)) to_the_river in
  assert_that (Lane.heading (next ~lead:80.)) (leads 80.)

let test_blends_smoothly_as_the_sides_part _ =
  (* 30 deg apart is halfway between 25 and 35: halfway between wall (20) and
     river (-10), i.e. 5 deg. *)
  let mid = sides ~wall:20. ~river:(-10.) () in
  assert_that (after [ (5, mid) ]) (leads 5.)

let test_road_heading_turns_gradually _ =
  (* After settling at 10 deg, a sudden 50 deg shift to -40 moves at most
     28 deg/s (5.6 deg per 200 ms), never snapping in one frame. *)
  let settled = following Lane.start [ (3, sides ~wall:10. ~river:0. ()) ] in
  let shifted =
    following ~from_ms:3_600. settled [ (3, sides ~river:(-40.) ()) ]
  in
  let deg = Option.get (Lane.heading shifted) in
  assert_that deg (lt (module Float_ord) 10.);
  assert_that deg (gt (module Float_ord) (-30.))

let test_sideless_leg_turns_gradually _ =
  let across = leg (On_ground { ground = Grass; after = Some Bare }) in
  let follow lane (i, picture) =
    Lane.follow
      (Lane.look lane (shown_at (200. *. float_of_int i) picture))
      across ~lead:0.
  in
  let right_open = on_ground ~blocked:(fun turn -> turn < 15.) nothing in
  let left_open = on_ground ~blocked:(fun turn -> turn > -15.) nothing in
  let settled =
    List.fold_left follow Lane.start (List.init 3 (fun i -> (i, right_open)))
  in
  let start_h = Option.get (Lane.heading settled) in
  let next = follow settled (3, left_open) in
  let deg = Option.get (Lane.heading next) in
  assert_that (start_h -. deg) (lt (module Float_ord) 10.)

let test_lane_stays_within_corridor_of_lead _ =
  (* A fall side stays clamped within 65 deg of the leg's initial lead whether
     the wall or the river leads, so waterfall mist cannot pull past it. *)
  let first = following ~lead:0. Lane.start [ (3, sides ~wall:(-20.) ()) ] in
  let wall_drifted =
    following ~from_ms:600. ~lead:(-100.) first [ (15, sides ~wall:(-120.) ()) ]
  in
  assert_that (Lane.heading wall_drifted) (leads ~within:1. (-65.));
  let river_first =
    following ~lead:0. Lane.start [ (3, sides ~river:(-20.) ()) ]
  in
  let river_drifted =
    following ~from_ms:600. ~lead:(-100.) river_first
      [ (15, sides ~river:(-120.) ()) ]
  in
  assert_that (Lane.heading river_drifted) (leads ~within:1. (-65.));
  (* Once the river is no longer leading, even after has_opened, the 65 deg
     fall-side guardrail still holds. *)
  let opened_then_wall =
    following ~from_ms:10_000. ~lead:(-100.)
      (following ~lead:0. Lane.start [ (17, sides ~river:(-20.) ()) ])
      [ (15, sides ~wall:(-90.) ()) ]
  in
  assert_that (Lane.heading opened_then_wall) (leads ~within:1. (-65.));
  let wall_right_first =
    following ~lead:0. Lane.start [ (3, sides ~river:0. ~wall:10. ()) ]
  in
  let wall_right_drifted =
    following ~from_ms:600. ~lead:80. wall_right_first
      [ (15, sides ~river:70. ~wall:80. ()) ]
  in
  assert_that (Lane.heading wall_right_drifted) (leads ~within:1. 12.)

let test_wall_yield_around_blocking_rock _ =
  let start = following ~lead:90. Lane.start [ (3, sides ~wall:80. ()) ] in
  (* 1. Upper ridge waterfall mist (Walk 47): wall at 76 is clear of the 25 deg
     guardrail, so riverbed at 10 stays clamped at 25. *)
  let mist =
    following ~from_ms:600. ~lead:25. start
      [ (15, on_ground (sides ~wall:76. ~river:10. ())) ]
  in
  assert_that (Lane.heading mist) (leads ~within:1. 25.);
  (* 2. Lower boulder blocking the 25 deg guardrail (Walk 48): wall at 17 with
     close Blocked across the right half and no left Drop yields past 25 to
     clear the rock (17 - 10 = 7 deg). *)
  let blocked_ahead turn = turn >= -5. in
  let boulder =
    following ~from_ms:600. ~lead:25. start
      [ (25, on_ground ~blocked:blocked_ahead (sides ~wall:17. ~river:5. ())) ]
  in
  assert_that (Lane.heading boulder) (leads ~within:1. 7.);
  (* 3. Full rock face across the bow (wall at -1): yields to 0 (90 deg off
     anchor), never turning west past max_off_anchor_deg into the chasm. *)
  let rock_face =
    following ~from_ms:600. ~lead:25. start
      [
        ( 30,
          on_ground ~blocked:blocked_ahead (sides ~wall:(-1.) ~river:(-15.) ())
        );
      ]
  in
  assert_that (Lane.heading rock_face) (leads ~within:1. 0.);
  (* 4. No close obstruction in near.ways: a noisy wall at 17 on clear ground
     never relaxes the 25 deg cliff guardrail. *)
  let open_grass =
    following ~from_ms:600. ~lead:25. start
      [ (15, on_ground (sides ~wall:17. ~river:5. ())) ]
  in
  assert_that (Lane.heading open_grass) (leads ~within:1. 25.);
  (* 5. Active cliff Drop on the fall side (turn < 0): never yield toward it
     even when blocked ahead. *)
  let cliff_left =
    following ~from_ms:600. ~lead:25. start
      [
        ( 15,
          on_ground ~blocked:blocked_ahead
            ~drop:(fun turn -> turn < -10.)
            (sides ~wall:17. ~river:5. ()) );
      ]
  in
  assert_that (Lane.heading cliff_left) (leads ~within:1. 25.)

let () =
  run_test_tt_main
    ("lane"
    >::: [
           "nothing to follow leads as the leg"
           >:: test_nothing_to_follow_leads_as_the_leg;
           "along the wall while the sides run together"
           >:: test_along_the_wall_while_the_sides_run_together;
           "along the river once the sides part"
           >:: test_along_the_river_once_the_sides_part;
           "the bank's rocks do not pull from the river"
           >:: test_the_banks_rocks_do_not_pull_from_the_river;
           "away from what stands near" >:: test_away_from_what_stands_near;
           "a turn aside does not add up" >:: test_a_turn_aside_does_not_add_up;
           "back to a wall strayed from" >:: test_back_to_a_wall_strayed_from;
           "not to the wall once the way has opened"
           >:: test_not_to_the_wall_once_the_way_has_opened;
           "time led by a landmark opens no way"
           >:: test_time_led_by_a_landmark_opens_no_way;
           "the next leg is not open yet" >:: test_the_next_leg_is_not_open_yet;
           "sides seen while turning are not the leg's"
           >:: test_sides_seen_while_turning_are_not_the_legs;
           "blends smoothly as the sides part"
           >:: test_blends_smoothly_as_the_sides_part;
           "road heading turns gradually" >:: test_road_heading_turns_gradually;
           "sideless leg turns gradually" >:: test_sideless_leg_turns_gradually;
           "lane stays within corridor of lead"
           >:: test_lane_stays_within_corridor_of_lead;
           "wall yield around blocking rock"
           >:: test_wall_yield_around_blocking_rock;
         ])
