(* Sv_avoid.Planned_dodge: one held turn from a wild Pokémon on the walk's way,
   none from one beside it, and back to the line. A fake walk runs as it is
   asked; the Pokémon are made up. *)
open OUnit2
open Matchers
open Fake_run

let radians = Sv_avoid.Overworld_camera.radians
let is want = equal_to ~printer:string_of_bool want
let ticks n = List.init n Fun.id

(* Past Pokémon standing at these places of a straight line, read [jitter] to
   the right of them: the run, and the least distance to one and the most off
   the line on the way. *)
let past ?(jitter = [| 0. |]) ?ground ~n wilds =
  let one (run, gone, nearest, farthest) i =
    let off = Line.off_line run.walk in
    let places = List.map (fun (a, c) -> (a -. gone, c -. off)) wilds in
    let read (ahead, side) =
      if ahead > 0. then Some (ahead, side +. jitter.(i mod Array.length jitter))
      else None
    in
    let run = picture ?ground run (List.filter_map read places) in
    let near = List.map (fun (a, c) -> Float.hypot a c) places in
    let gone =
      gone +. (step_ms /. 1000. *. cos (radians (List.hd run.turns)))
    in
    ( run,
      gone,
      List.fold_left Float.min nearest near,
      Float.max farthest (Float.abs off) )
  in
  let run, _, nearest, farthest =
    List.fold_left one (start Line.on_line, 0., Float.infinity, 0.) (ticks n)
  in
  (run, nearest, farthest)

let dodges = List.filter (fun deg -> Float.abs deg >= 15.)
let at_least low = ge (module Float_ord) low
let at_most high = le (module Float_ord) high
let off_by_at_most far = field Float.abs (at_most far)
let off_line run = Line.off_line run.walk

(* The sides turned to, one after the other; straight on between two is none. *)
type side = Left | Right [@@deriving show]

let sides run =
  let add sides deg =
    let side = if deg > 0. then Right else Left in
    match sides with last :: _ when last = side -> sides | _ -> side :: sides
  in
  List.rev (List.fold_left add [] (List.rev (dodges run.dodged)))

let turned_to want =
  field sides (elements_are (List.map (equal_to ~printer:show_side) want))

let clear_of_it = at_least (Sv_avoid.Dodge_ways.clearance -. 0.1)

(* Read much too near it seems to run along, and it stands: the first turn is
   enough, and none wider follows. *)
let one_turn_from_one_read_too_near _ =
  let widest line place =
    let run, _ = List.fold_left too_near (start line, place) (ticks 200) in
    widest_dodge run
  in
  assert_that
    (List.map (widest Line.on_line) [ (4., 0.6); (4., -0.6); (5., 0.3) ])
    (each (float_equal 15.));
  assert_that (widest line_to_the_right (4., 0.6)) (float_equal 15.)

let none_for_one_beside_the_way _ =
  let none wilds =
    let run, _, _ = past ~n:40 wilds in
    assert_that (dodges run.turns) is_empty
  in
  none [];
  none [ (1.8, 0.9); (2.2, -1.) ];
  none [ (3., 2.) ]

let passed_and_the_line_regained _ =
  let run, nearest, _ = past ~n:120 [ (3., 0.2) ] in
  assert_that run (turned_to [ Left ]);
  assert_that nearest clear_of_it;
  assert_that (off_line run) (off_by_at_most 0.1)

let one_turn_whatever_side_it_is_read _ =
  let jitter = [| 0.; 0.12; -0.1; 0.08; -0.12; 0.1 |] in
  let run, _, _ = past ~jitter ~n:26 [ (2.5, 0.) ] in
  assert_that run (field sides (size_is 1))

(* 0.7 a side: every turn stays in it, and one on the line is still passed. *)
let stays_in_its_room _ =
  let ground = free_by () in
  let _, nearest, farthest = past ~ground ~n:60 [ (2.6, -0.05); (5., 0.1) ] in
  assert_that farthest (at_most 0.75);
  assert_that nearest (at_least 0.5)

let only_the_other_side_is_free _ =
  let ground = free_by ~left:1. ~right:0.2 () in
  let run, nearest, _ = past ~ground ~n:40 [ (2.6, -0.1) ] in
  assert_that run (turned_to [ Left ]);
  assert_that nearest (at_least 0.5)

let two_are_passed_on_one_side _ =
  let run, nearest, _ = past ~n:35 [ (2.5, 0.4); (2.5, -0.4) ] in
  assert_that run (field sides (size_is 1));
  assert_that nearest (at_least (Sv_avoid.Dodge_ways.clearance -. 0.15))

(* A Pokémon that stands to the right, read half a second of running farther to
   the right from the [jump]th look on: a second one to the tracks. *)
let read_as_two ~side ~jump =
  let look (run, gone) i =
    let read = if i >= jump then 0.5 else 0. in
    let place = (2.4 -. gone, side +. read -. off_line run) in
    let run = picture ~ms:33. run [ place ] in
    (picture ~ms:267. run [ place ], gone +. 0.3)
  in
  fst (List.fold_left look (start Line.on_line, 0.) (ticks 7))

let never_across_one_read_as_two _ =
  let runs =
    List.concat_map
      (fun side ->
        List.map (fun jump -> read_as_two ~side ~jump) [ 3; 4; 5; 6 ])
      [ 0.1; 0.2; 0.3; 0.4; 0.5 ]
  in
  assert_that runs
    (each (field (fun r -> List.length (sides r)) (le (module Int_ord) 1)))

(* Each place is read twice, 100 ms apart: 2.58 s away is in reach and 2.73 s is not, and the
   turn made at the first is kept. *)
let held_while_the_distance_wobbles _ =
  let see run (ahead, side) =
    let shown run = [ (ahead, side -. off_line run) ] in
    let run = picture run (shown run) in
    picture run (shown run)
  in
  let after = List.fold_left see (start Line.on_line) in
  let coming = [ (3.1, -0.2); (2.91, -0.21); (2.58, -0.22) ]
  and near = [ (2.73, -0.25); (2.07, -0.23); (1.69, -0.22); (1.34, -0.21) ] in
  assert_that (after coming) (turned_to [ Right ]);
  let made = List.length (dodges (after coming).dodged) in
  let on = after (coming @ near) in
  assert_that on (turned_to [ Right ]);
  assert_that
    (List.length (dodges on.dodged))
    (ge (module Int_ord) (made + (2 * List.length near) - 1))

(* The wobble in the distance of one that stands far to the left is no speed
   toward the walk. *)
let far_to_the_side =
  [
    [ (4.64, -2.35); (4.63, -2.51); (4.4, -2.5); (4.2, -2.6); (2.98, -2.45) ]
    @ [ (3.17, -2.12); (2.14, -1.71); (1.74, -1.61) ];
    [ (4.84, -1.52); (4.32, -1.47); (3.89, -1.43); (3.39, -1.38) ]
    @ [ (3.09, -1.36); (2.68, -1.33); (2.37, -1.29); (1.98, -1.26) ];
  ]

let none_for_one_far_to_the_side _ =
  let see run place =
    let once run ms = picture ~ms run [ place ] in
    List.fold_left once run [ 1.; 1.; 198. ]
  in
  let turns read = (List.fold_left see (start Line.on_line) read).turns in
  assert_that (List.concat_map turns far_to_the_side) (each (float_equal 0.))

(* A boulder 0.6 to the right of the line, a Pokémon a little left of the line:
   the turn that clears it on the right runs into the boulder. *)
let not_into_a_boulder _ =
  let ground = { wide with rocks = [ (1., 0.6); (1.3, 0.7) ] } in
  let one run i =
    let gone = float_of_int i *. step_ms /. 1000. in
    picture ~ground run [ (1.6 -. gone, -0.1 -. off_line run) ]
  in
  assert_that
    (List.fold_left one (start Line.on_line) (ticks 6))
    (turned_to [ Left ])

(* A ledge comes in from the left, and one Pokémon stands a little to the right
   of the way: the turn that clears it on the left runs over the ledge, later
   than a rock is looked for. *)
let not_over_a_known_ledge _ =
  let turned known =
    let ground = { wide with known } in
    let one run i =
      let gone = float_of_int i *. step_ms /. 1000. in
      picture ~ground run [ (2.2 -. gone, 0.15 -. off_line run) ]
    in
    List.fold_left one (start Line.on_line) (ticks 6)
  in
  let ledge = List.init 40 (fun i -> (1.7 +. (0.1 *. float_of_int i), -0.6)) in
  assert_that (turned []) (turned_to [ Left ]);
  assert_that (turned ledge) (turned_to [ Right ])

(* Led off its line to the left, where a ledge begins farther on: the way back
   is steep enough to pass it. *)
let back_before_a_known_ledge _ =
  let off = Line.moved Line.on_line ~dt_ms:1200. ~deg:(-30.) in
  let ledge = List.init 40 (fun i -> (1.9 +. (0.1 *. float_of_int i), -0.35)) in
  let nearest known =
    let ground = { wide with known } in
    let one (run, least) _ =
      let run = picture ~ground run [] in
      let x, y = Sv_motion.Walk_pose.at (Line.pose run.walk) in
      let gap (a, c) = Float.hypot (a -. x) (c -. y) in
      (run, List.fold_left Float.min least (List.map gap ledge))
    in
    List.fold_left one (start off, Float.infinity) (ticks 25)
  in
  assert_that (snd (nearest [])) (at_most 0.2);
  assert_that (nearest ledge)
    (pair (field off_line (float_equal ~epsilon:0.1 0.)) (at_least 0.25))

(* {1 The way back beside known ground} *)

(* Led off its line, to the left unless told: the turn back there, with known
   points this far from the player, each this much to the right of the turn made
   without any. *)
let turn_back_past ?(led = -30.) points =
  let walk = Line.moved Line.on_line ~dt_ms:1200. ~deg:led in
  let run = picture (start walk) [] in
  let back known =
    Planned.own_turn run.plan ~ground:{ wide with known } ~walk:run.walk
  in
  let pose = Line.pose run.walk in
  let known (far, deg) =
    let heading = Pose.heading pose +. back [] +. deg in
    Sv_motion.Plane_frame.placed { at = Pose.at pose; heading } (far, 0.)
  in
  back (List.map known points) -. back []

let steeper_by deg = float_equal ~epsilon:0.01 deg

let known_ground_looked_for_this_far _ =
  assert_that (turn_back_past [ (1., 0.) ]) (gt (module Float_ord) 0.);
  assert_that (turn_back_past [ (1.6, 0.) ]) (steeper_by 0.)

let the_same_on_either_side _ =
  let to_the_right = turn_back_past [ (1., 0.) ] in
  assert_that
    (turn_back_past ~led:30. [ (1., 0.) ])
    (steeper_by (-.to_the_right))

(* 0.4 to the left of the way: more than it needs. *)
let no_steeper_than_needed _ =
  assert_that (turn_back_past [ (0.72, -33.7) ]) (steeper_by 0.)

(* Known points across the turns tried, the widest gap between them 20 degrees
   to the right: too narrow. *)
let the_roomiest_when_none_is_clear _ =
  let across = [ 0.; 40.; 50. ] in
  assert_that
    (turn_back_past (List.map (fun deg -> (0.8, deg)) across))
    (steeper_by 20.)

(* Known points too near every turn tried: the farther a turn is from them, the
   roomier, and the way back stays within 45 degrees on either side. *)
let never_wider_than_the_widest_dodge _ =
  let way_back ~led ~side =
    let walk = Line.moved Line.on_line ~dt_ms:1200. ~deg:led in
    let run = picture (start walk) [] in
    let unturned = Planned.own_turn run.plan ~ground:wide ~walk:run.walk in
    let points = List.map (fun deg -> (0.8, side *. deg)) [ 0.; 10.; 20. ] in
    side *. (unturned +. turn_back_past ~led points)
  in
  let nearly_45 = all_of [ gt (module Float_ord) 40.; at_most 45. ] in
  assert_that (way_back ~led:(-30.) ~side:1.) nearly_45;
  assert_that (way_back ~led:30. ~side:(-1.)) nearly_45

(* Far off its line, the camera a degree away from the line's heading and no
   ground known: whole steps from that heading would come to 46 degrees. *)
let no_wider_with_the_camera_off_the_line _ =
  let way_back side =
    let far = Line.moved Line.on_line ~dt_ms:6000. ~deg:(-30. *. side) in
    let walk = Line.moved far ~camera_turn:(-.side) ~dt_ms:0. ~deg:0. in
    let run = picture (start walk) [] in
    side *. Planned.own_turn run.plan ~ground:wide ~walk:run.walk
  in
  let widest = float_equal ~epsilon:0.01 45. in
  assert_that (way_back 1.) widest;
  assert_that (way_back (-1.)) widest

(* Run toward the camera, the walk sees nothing of its way: a turn made before
   is over. *)
let over_once_the_way_is_out_of_view _ =
  let towards run _ = picture run [ (1.5, 0.) ] in
  let run = List.fold_left towards (start Line.on_line) (ticks 5) in
  assert_that (Planned.dodging run.plan) (equal_to true);
  let run = look ~stick:(0., -1.) run nothing in
  assert_that (Planned.dodging run.plan) (equal_to false)

(* A swap of sticks in a bend left the camera 12 degrees round too far. *)
let back_to_its_line_whatever_took_it_off _ =
  let line = Line.on_path (Sv_motion.Recorded_path.straight ~length:20.) in
  let walk = Line.moved line ~camera_turn:12. ~dt_ms:step_ms ~deg:0. in
  let off run _ =
    let run = picture run [] in
    (run, off_line run)
  in
  let _, offs = List.fold_left_map off (start walk) (ticks 100) in
  assert_that offs (each (off_by_at_most 0.4))

(* At the end of the free ground beside a Pokémon that runs with the walk; its
   place beside the line is corrected by a few hundredths a picture. *)
let along_the_edge_of_its_room _ =
  let ground = free_by ~left:0.7 ~right:0.7 () in
  let one run i =
    let run = picture ~ms:300. ~ground run [ (1.2, 0.3) ] in
    let deg = if i mod 4 < 2 then 90. else -90. in
    { run with walk = Line.moved run.walk ~dt_ms:50. ~deg }
  in
  let run = List.fold_left one (start Line.on_line) (ticks 40) in
  let times_out (n, last) deg =
    ((if deg <= -15. && last > -15. then n + 1 else n), deg)
  in
  assert_that
    (fst (List.fold_left times_out (0, 0.) (List.rev run.turns)))
    (equal_to ~printer:string_of_int 1)

(* A walk that stands, its stick at rest, has no way to turn from. *)
let none_while_it_stands _ =
  let turns stick =
    let one run _ =
      look ~stick run { nothing with pokemon = [ place (1.5, 0.) ] }
    in
    dodges (List.fold_left one (start Line.on_line) (ticks 15)).turns
  in
  assert_that (turns (0., 1.)) (not_ is_empty);
  assert_that (turns (0., 0.)) is_empty

(* One in view far from the way changes nothing of how a bend is run. *)
let a_bend_is_run_as_without_any _ =
  let bend =
    Sv_motion.Recorded_path.of_points [ (0., 0.); (2., 0.); (4., 2.) ]
  in
  let run places =
    let one run _ = picture run places in
    (List.fold_left one (start (Line.on_path bend)) (ticks 40)).turns
  in
  assert_that
    (run [ (3.7, -2.5) ])
    (elements_are (List.map float_equal (run [])))

let no_steep_turn_at_the_lines_end _ =
  let line = Line.on_path (Sv_motion.Recorded_path.straight ~length:3.) in
  let near = List.init 5 (fun i -> (2. -. (0.1 *. float_of_int i), 0.1)) in
  let run = List.fold_left (fun r p -> picture r [ p ]) (start line) near in
  (* The turns made on the way back, once within 0.3 of the line. *)
  let last run _ =
    let off = Float.abs (off_line run) and made = List.length run.dodged in
    let run = picture run [] in
    let own = List.length run.dodged = made in
    (run, if own && off <= 0.3 then List.hd run.turns else 0.)
  in
  assert_that run.dodged (not_ is_empty);
  assert_that
    (snd (List.fold_left_map last run (ticks 24)))
    (each (off_by_at_most 10.))

let none_from_one_far_off_that_left _ =
  let one run i =
    let ahead = 4.6 -. (0.2 *. float_of_int i) in
    picture run (if i < 7 then [ (ahead, 0.1) ] else [])
  in
  let run = List.fold_left one (start Line.on_line) (ticks 15) in
  assert_that (dodges run.dodged) is_empty

(* Where a Pokémon may first be read, ahead and right. If it stands there the
   walk must pass it, farther than the 0.25 at which a battle starts. *)
let first_read =
  [ (1.09, -0.68); (2.02, 1.19); (1.08, 0.09); (1.17, 0.26); (0.93, -1.07) ]
  @ [ (1.6, 0.25); (2.86, -0.21); (2.13, 0.82); (1.68, 0.32); (1.54, -0.05) ]
  @ [ (1.53, -0.15); (2.0, 0.6); (1.4, 0.5); (1.5, 0.4); (1.2, -0.2) ]

let passed_wherever_first_read _ =
  let nearest place =
    let _, nearest, _ = past ~n:40 [ place ] in
    nearest
  in
  assert_that (List.map nearest first_read) (each (at_least 0.35))

(* About 1 ahead all the time: it runs off a little slower than the walk, which
   would catch it up. *)
let from_one_that_runs_ahead _ =
  let ahead = [ 1.08; 0.98; 0.95; 1.02; 1.; 0.92; 0.94; 0.96; 0.96; 0.98 ] in
  let see run ahead = picture ~ms:200. run [ (ahead, 0.12) ] in
  let run = List.fold_left see (start Line.on_line) ahead in
  assert_that (dodges run.dodged) (not_ is_empty)

let believed run = List.length (Planned.believed run.plan ~walk:run.walk)
let count n = equal_to ~printer:string_of_int n

(* Many readings of one picture are one sighting. *)
let one_picture_is_not_believed _ =
  let one run _ = picture ~ms:1. run [ (1.2, 0.) ] in
  let run = List.fold_left one (start Line.on_line) (ticks 5) in
  assert_that (believed run) (count 0);
  assert_that run.dodged is_empty

(* Gone behind the subtitles: not read any more, but something is still where
   it stood. *)
let kept_while_something_is_there _ =
  let after ~still =
    let one run i =
      let there = [ place (2. -. (step_ms /. 1000. *. float_of_int i), 0.7) ] in
      look run
        (if i < 8 then { nothing with pokemon = there }
         else { nothing with doubtful = (if still then there else []) })
    in
    List.fold_left one (start Line.on_line) (ticks 18)
  in
  assert_that (believed (after ~still:true)) (count 1);
  assert_that (believed (after ~still:false)) (count 0)

let nothing_from_doubtful_ones _ =
  let doubtful = [ place (1.5, 0.) ] in
  let one run _ = look run { nothing with doubtful } in
  let run = List.fold_left one (start Line.on_line) (ticks 10) in
  assert_that run.dodged is_empty

(* A "!" over one near: run from, but not on a way the camera does not show. *)
let from_a_mark_in_view _ =
  let near = place (1.4, 0.2) in
  let alert : Sv_avoid.Things_seen.alert =
    { bearing_deg = 8.; under = Some near }
  in
  let one stick run _ =
    look ~ms:50. ~stick run
      { nothing with pokemon = [ near ]; alert = Some alert }
  in
  let turned stick =
    let run = List.fold_left (one stick) (start Line.on_line) (ticks 5) in
    Planned.escaping run.plan ~t_ms:200.
  in
  assert_that (turned (0., 1.)) (is true);
  assert_that (turned (0., -1.)) (is false)

(* The stick points 45 right in the picture: a mark 20 right of the picture's
   middle is on the left of the way run. *)
let from_a_mark_beside_a_slanted_stick _ =
  let alert : Sv_avoid.Things_seen.alert =
    { bearing_deg = 20.; under = None }
  in
  let run =
    look ~stick:(0.7, 0.7) (start Line.on_line)
      { nothing with alert = Some alert }
  in
  assert_that run.dodged (elements_are [ float_equal 45. ])

(* The picture shows no ground on that side, and no room is known. *)
let not_to_a_side_without_ground _ =
  let turned sides =
    let one run i =
      let ahead = 2.2 -. (step_ms /. 1000. *. float_of_int i) in
      look ~ground:(free_by ()) run
        {
          nothing with
          pokemon = [ place (ahead, 0.1 -. off_line run) ];
          sides = Some sides;
        }
    in
    List.fold_left one (start Line.on_line) (ticks 6)
  in
  assert_that
    (turned { left_blocked = false; right_blocked = false })
    (turned_to [ Left ]);
  assert_that
    (turned { left_blocked = true; right_blocked = false })
    (turned_to [ Right ])

(* Dodging, then past it and back on the line. *)
let away_until_back_on_the_line _ =
  let see run i = picture run [ (1.6 -. (0.1 *. float_of_int i), 0.1) ] in
  let run = List.fold_left see (start Line.on_line) (ticks 6) in
  assert_that (Planned.away (start Line.on_line).plan) (is false);
  assert_that (Planned.away run.plan) (is true);
  let back = List.fold_left (fun r _ -> picture r []) run (ticks 110) in
  assert_that (Planned.away back.plan) (is false);
  assert_that (off_line back) (off_by_at_most 0.1)

let nothing_dodged_from_its_stand _ =
  let see run _ = picture run [ (1.5, 0.1) ] in
  let run = List.fold_left see (start Line.on_line) (ticks 5) in
  assert_that (Planned.dodging run.plan) (is true);
  let plan = Planned.standing run.plan in
  assert_that (Planned.dodging plan) (is false);
  assert_that (Planned.away plan) (is false);
  assert_that
    (Planned.turn plan ~ground:wide ~walk:run.walk ~t_ms:run.at_ms)
    is_none

(* 0.55 left of its line in 0.7 of free ground, less the player's half width. *)
let the_room_ends_the_turn_held _ =
  let walk = Line.moved Line.on_line ~dt_ms:550. ~deg:(-90.) in
  let plan = (start walk).plan in
  let out ground held = Planned.out_of_room plan ~ground ~walk ~held in
  let narrow = free_by ~left:0.7 ~right:0.7 () in
  assert_that (out narrow (-30.)) (is true);
  assert_that (out narrow 30.) (is false);
  assert_that (out wide (-30.)) (is false)

(* 0.6 free on the left: a dodge to that side runs along the edge, and is held
   for a while once its Pokémon is passed. *)
let along_the_left_edge () =
  let ground = free_by ~left:0.6 ~right:1.9 () in
  let see (run, gone) _ =
    let shown = (2.6 -. gone, 0.3 -. off_line run) in
    let run = picture ~ground run (if fst shown > 0. then [ shown ] else []) in
    (run, gone +. (step_ms /. 1000. *. cos (radians (List.hd run.turns))))
  in
  (ground, fst (List.fold_left see (start Line.on_line, 0.) (ticks 29)))

(* Another one shows a "!" meanwhile, ahead on the left. *)
let from_a_mark_while_along_the_edge _ =
  let ground, run = along_the_left_edge () in
  assert_that (Planned.dodging run.plan) (is true);
  assert_that run.turns (field List.hd (float_equal 0.));
  let near = place (1.4, -0.5) in
  let alert : Sv_avoid.Things_seen.alert =
    { bearing_deg = -20.; under = Some near }
  in
  let run =
    look ~ground run { nothing with pokemon = [ near ]; alert = Some alert }
  in
  assert_that run.turns (field List.hd (at_least 15.))

(* Pushed past the edge, the dodge leads back in: that turn stays in the room. *)
let the_turn_back_in_stays_in_the_room _ =
  let ground, run = along_the_left_edge () in
  let walk = Line.moved run.walk ~dt_ms:200. ~deg:(-90.) in
  let turn = Planned.turn run.plan ~ground ~walk ~t_ms:run.at_ms in
  let out held = Planned.out_of_room run.plan ~ground ~walk ~held in
  assert_that turn (is_some_and (at_least 5.));
  assert_that (Option.map out turn) (is_some_and (is false));
  assert_that (out (-15.)) (is true)

let () =
  run_test_tt_main
    ("Sv_avoid.Planned_dodge"
    >::: [
           "none for one beside the way" >:: none_for_one_beside_the_way;
           "none for one far to the side" >:: none_for_one_far_to_the_side;
           "passed, and the line regained" >:: passed_and_the_line_regained;
           "one turn, whatever side it is read"
           >:: one_turn_whatever_side_it_is_read;
           "held while the distance wobbles" >:: held_while_the_distance_wobbles;
           "stays in its room" >:: stays_in_its_room;
           "only the other side is free" >:: only_the_other_side_is_free;
           "two are passed on one side" >:: two_are_passed_on_one_side;
           "one turn from one read too near" >:: one_turn_from_one_read_too_near;
           "never across one read as two" >:: never_across_one_read_as_two;
           "not into a boulder" >:: not_into_a_boulder;
           "not over a known ledge" >:: not_over_a_known_ledge;
           "back before a known ledge" >:: back_before_a_known_ledge;
           "known ground looked for this far"
           >:: known_ground_looked_for_this_far;
           "the way back is the same on either side" >:: the_same_on_either_side;
           "no steeper than needed" >:: no_steeper_than_needed;
           "the roomiest when none is clear" >:: the_roomiest_when_none_is_clear;
           "never wider than the widest dodge"
           >:: never_wider_than_the_widest_dodge;
           "no wider with the camera off the line"
           >:: no_wider_with_the_camera_off_the_line;
           "over once the way is out of view"
           >:: over_once_the_way_is_out_of_view;
           "back to its line, whatever took it off"
           >:: back_to_its_line_whatever_took_it_off;
           "along the edge of its room" >:: along_the_edge_of_its_room;
           "none while it stands" >:: none_while_it_stands;
           "a bend is run as without any" >:: a_bend_is_run_as_without_any;
           "no steep turn at the line's end" >:: no_steep_turn_at_the_lines_end;
           "none from one far off that left" >:: none_from_one_far_off_that_left;
           "passed wherever it is first read" >:: passed_wherever_first_read;
           "from one that runs ahead" >:: from_one_that_runs_ahead;
           "one picture is not believed" >:: one_picture_is_not_believed;
           "kept while something is there" >:: kept_while_something_is_there;
           "nothing from doubtful ones" >:: nothing_from_doubtful_ones;
           "from a mark in view" >:: from_a_mark_in_view;
           "from a mark beside a slanted stick"
           >:: from_a_mark_beside_a_slanted_stick;
           "not to a side without ground" >:: not_to_a_side_without_ground;
           "away until back on the line" >:: away_until_back_on_the_line;
           "nothing dodged from its stand" >:: nothing_dodged_from_its_stand;
           "the room ends the turn held" >:: the_room_ends_the_turn_held;
           "from a mark while along the edge"
           >:: from_a_mark_while_along_the_edge;
           "the turn back in stays in the room"
           >:: the_turn_back_in_stays_in_the_room;
           ( "companions at start are tracked without dodging" >:: fun _ ->
             let run =
               {
                 (start Line.on_line) with
                 plan =
                   Planned.start ~companions:true
                     Sv_motion.Loop_delays.on_console;
               }
             in
             (* Three companions stand ahead at start and jog alongside as
                    the walk moves forward: continuity absorbs them, 0 dodges. *)
             let step run i =
               let dt = float_of_int i *. step_ms /. 1000. in
               let ahead = 2.0 -. (0.7 *. dt) in
               picture run [ (ahead, -0.8); (ahead +. 0.2, 0.0); (ahead, 0.7) ]
             in
             let run = List.fold_left step run (ticks 20) in
             assert_that run.dodged is_empty;
             assert_that (believed run) (count 0);
             (* Past the start pad, a wild Pokémon ahead is still dodged. *)
             let wild run i =
               let dt = float_of_int i *. step_ms /. 1000. in
               picture run [ (2.5 -. dt, 0.1) ]
             in
             let run = List.fold_left wild run (ticks 15) in
             assert_that (dodges run.dodged) (not_ is_empty) );
         ])
