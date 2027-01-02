(* What a led walk wishes of its camera (Sv_walk_live.Camera_leveller): on what
   recorded stretches of console walks showed (camera_levels.json), each run on
   straight ahead, then on made-up pictures. The recorded cameras do not answer:
   only what each picture asks for is looked at. *)

open OUnit2
open Matchers
module Leveller = Sv_walk_live.Camera_leveller
module Sticks = Sv_ways.Path_sticks
module Estimate = Sv_place.Walk_estimate
module Args = Sv_rules.Walk_args
module Json = Yojson.Safe.Util

type picture = { at_ms : float; edge_row : float option; tilt : float option }

(* {1 A walk straight ahead} *)

let move ?(x = 0.) ?(right_stick = (0., 0.)) hold_ms : Args.stick_move =
  { x; y = 1.; right_stick; hold_ms; jump = false; dash = false }

type walk = {
  mutable level : Leveller.t;
  estimate : Estimate.t ref;
  on_level_ground : t_ms:float -> bool;
  downhill : bool;
}

let estimate moves =
  Estimate.sent
    (Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
       ~tilt:Estimate.lowered_tilt
       { x = 0.; y = 0.; heading = 0. })
    { asked_ms = 0.; from_ms = 0.; moves }

let shown t { at_ms; edge_row; tilt } =
  let read tilt =
    t.estimate := Estimate.tilt_read !(t.estimate) ~taken_ms:at_ms tilt
  in
  Option.iter read tilt;
  t.level <-
    Leveller.on t.level (Picture (Far_view_picture.shows ~at_ms ~edge_row))

(* Asked for sticks that start a moment later. *)
let swap_ms = float_of_int Sv_motion.Loop_delays.on_console.swap_ms

let wish t t_ms =
  let on_level_ground = t.on_level_ground in
  let wish, level =
    Leveller.wish t.level !(t.estimate) ~on_level_ground ~downhill:t.downhill
      ~t_ms ~start_ms:(t_ms +. swap_ms)
  in
  t.level <- level;
  wish

(* It has set off for 200 s. *)
let on_the_way ?(when_lost = Sv_motion.Camera_level.Level)
    ?(on_level_ground = fun ~t_ms:_ -> false) ?(downhill = false)
    ?(opening = [ move 200_000 ]) () =
  let level = Leveller.make ~picture:Far_view_picture.picture ~when_lost in
  { level; estimate = ref (estimate opening); on_level_ground; downhill }

type push = { start_ms : float; up : float; hold_ms : int }

let push_of t_ms wish =
  let moves = Sticks.tilted Sv_motion.Motion.on_foot wish [ move 4_000 ] in
  List.find_opt (fun (m : Args.stick_move) -> m.right_stick <> (0., 0.)) moves
  |> Option.map (fun (m : Args.stick_move) ->
         {
           start_ms = t_ms +. swap_ms;
           up = snd m.right_stick;
           hold_ms = m.hold_ms;
         })

let pushes ?on_level_ground pictures =
  let t = on_the_way ?on_level_ground () in
  let answer (p : picture) =
    let p = { p with at_ms = p.at_ms +. 1_000. } in
    shown t p;
    push_of p.at_ms (wish t p.at_ms)
  in
  List.filter_map answer pictures

(* {1 The recorded stretches} *)

let picture json =
  match Json.to_list json with
  | [ at; edge; tilt ] ->
      {
        at_ms = Json.to_number at;
        edge_row = Json.to_number_option edge;
        tilt = Json.to_number_option tilt;
      }
  | _ -> assert_failure "a picture is ms, edge, tilt"

let stretch what =
  Yojson.Safe.from_file "camera_levels.json"
  |> Json.member "stretches" |> Json.to_list
  |> List.find (fun s -> Json.to_string (Json.member "what" s) = what)
  |> Json.member "pictures" |> Json.to_list |> List.map picture

let asks_nothing what _ = assert_that (pushes (stretch what)) is_empty

(* It has to look up soon after the maps stop reading, and goes on as long as it
   is not answered. *)
let test_only_grass _ =
  let pushes = pushes (stretch "only grass after the river") in
  let first = List.hd pushes in
  assert_that first.start_ms (lt (module Float_ord) 8_500.);
  assert_that (List.length pushes) (gt (module Int_ord) 6);
  List.iter
    (fun push ->
      assert_that push.up (float_equal 0.35);
      assert_that push.hold_ms (lt (module Int_ord) 500))
    pushes

(* Known to be level, the same ground has it look up as soon as the walk is
   there: here, a second in. *)
let test_level_ground_after_the_river _ =
  let on_level_ground ~t_ms = t_ms >= 2_000. in
  let pushes = pushes ~on_level_ground (stretch "only grass after the river") in
  assert_that (List.hd pushes).start_ms (lt (module Float_ord) 2_800.)

(* {1 Made-up pictures} *)

let row_of_top = 0.
let mid = 540.
let grass ?tilt ?(row = row_of_top) at_ms = { at_ms; edge_row = Some row; tilt }

(* So long after the start no map has read a picture. *)
let lost_ms = 6_000.

let test_rests_between_pushes _ =
  let starts =
    List.init 30 (fun i -> grass (lost_ms +. float_of_int (i * 100)))
    |> pushes
    |> List.map (fun p -> p.start_ms)
  in
  assert_that starts (elements_are [ float_equal 7_160.; float_equal 8_660. ])

(* Each picture read begins the wait anew. *)
let test_waits_while_places_are_read _ =
  let read_until until_ms =
    List.init 150 (fun i -> float_of_int (i * 100))
    |> List.map (fun at_ms ->
           if at_ms <= until_ms then grass ~tilt:38. at_ms else grass at_ms)
    |> pushes
  in
  assert_that (read_until 15_000.) is_empty;
  assert_that (List.hd (read_until 5_000.)).start_ms (float_equal 12_160.)

let as_it_is = equal_to Sticks.As_it_is

(* What was sent since the picture has not shown yet: it is not asked twice. *)
let test_what_was_sent_counts _ =
  let t =
    on_the_way
      ~opening:[ move 1_000; move ~right_stick:(0., 0.35) 300; move 9_000 ]
      ()
  in
  shown t (grass ~tilt:12. ~row:270. 1_000.);
  assert_that (wish t 1_100.) as_it_is

let asks_to_look_up =
  matching ~msg:"a tilt up"
    (function Sticks.Tilt { by; _ } when by < 0. -> Some by | _ -> None)
    __

(* A push just before the picture, which does not show it yet, one since, and
   one still to come before the new sticks. *)
let test_all_pushes_count_that_it_does_not_show _ =
  let up = move ~right_stick:(0., 0.35) 100 in
  let opening = [ move 6_900; up; move 100; up; move 100; up; move 9_000 ] in
  let t = on_the_way ~on_level_ground:(fun ~t_ms:_ -> true) ~opening () in
  shown t (grass ~tilt:22. ~row:65. 7_000.);
  let looks t_ms = Estimate.tilt !(t.estimate) ~t_ms in
  let start_ms = 7_300. +. swap_ms in
  let tilted = looks start_ms -. 22. in
  assert_that tilted (lt (module Float_ord) (-9.));
  match wish t 7_300. with
  | As_it_is -> assert_failure "no tilt"
  | Tilt { by; from } ->
      assert_that from (float_equal ~epsilon:0.01 (looks start_ms));
      let wanted = Sv_readers.Grass_edge.degrees_below 65. -. tilted in
      assert_that by (float_equal ~epsilon:0.01 wanted)

let by ?on_level_ground picture =
  let t = on_the_way ?on_level_ground () in
  shown t picture;
  match wish t picture.at_ms with As_it_is -> 0. | Tilt { by; _ } -> by

(* On ground that may slope: a camera that looks down so far sees the horizon at
   its picture's top, one that looks farther down may see a slope. *)
let test_grass_to_the_top_by_the_tilt _ =
  assert_that (by (grass ~tilt:28. 1_000.)) (float_equal (-8.));
  assert_that (by (grass ~tilt:32. 1_000.)) (float_equal 0.)

let test_down_again _ =
  assert_that
    (by (grass ~tilt:(-3.) ~row:695. 1_000.))
    (gt (module Float_ord) 6.)

let test_from_no_lower_than_a_lowered_camera _ =
  let t = on_the_way ~on_level_ground:(fun ~t_ms:_ -> true) () in
  shown t (grass ~tilt:38. 1_000.);
  match wish t 1_000. with
  | As_it_is -> assert_failure "no tilt"
  | Tilt { from; _ } -> assert_that from (float_equal Estimate.lowered_tilt)

(* A push up since the picture counts from where the camera looked then, not from
   the lowest it is taken to look. *)
let test_a_push_from_below_a_lowered_camera _ =
  let up = move ~right_stick:(0., 0.35) 300 in
  let opening = [ move 1_050; up; move 9_000 ] in
  let t = on_the_way ~on_level_ground:(fun ~t_ms:_ -> true) ~opening () in
  shown t (grass ~tilt:38. 1_000.);
  let looks = Estimate.tilt !(t.estimate) ~t_ms:(1_500. +. swap_ms) in
  assert_that looks (lt (module Float_ord) (Estimate.lowered_tilt -. 1.));
  match wish t 1_500. with
  | As_it_is -> assert_failure "no tilt"
  | Tilt { from; _ } -> assert_that from (float_equal ~epsilon:0.01 looks)

(* How long no map has read a picture counts up to the asking, not up to the
   picture. *)
let test_lost_by_the_time_it_is_asked _ =
  let asked t_ms =
    let t = on_the_way () in
    shown t (grass (lost_ms -. 100.));
    wish t t_ms
  in
  assert_that (asked (lost_ms -. 1.)) as_it_is;
  assert_that (asked lost_ms) asks_to_look_up

(* A walk that reads no maps: only ground known to be level has it look up. *)
let test_lost_where_the_ground_may_slope _ =
  let asked level =
    let on_level_ground ~t_ms:_ = level in
    let t = on_the_way ~when_lost:May_slope ~on_level_ground () in
    shown t (grass (lost_ms +. 900.));
    wish t (lost_ms +. 1_000.)
  in
  assert_that (asked false) as_it_is;
  assert_that (asked true) asks_to_look_up

(* The wait after a tilt goes on through a battle. *)
let test_rests_through_a_battle _ =
  let t = on_the_way ~on_level_ground:(fun ~t_ms:_ -> true) () in
  shown t (grass 7_000.);
  assert_that (wish t 7_000.) asks_to_look_up;
  t.level <- Leveller.on t.level (Fled 7_500.);
  shown t (grass 7_600.);
  assert_that (wish t 8_400.) as_it_is;
  assert_that (wish t 8_500.) asks_to_look_up

(* What counts is the ground the picture was taken on. *)
let test_level_where_the_picture_was_taken _ =
  let level_until until_ms ~t_ms = t_ms <= until_ms in
  let asked until_ms =
    let t = on_the_way ~on_level_ground:(level_until until_ms) () in
    shown t (grass 1_000.);
    wish t 1_200.
  in
  assert_that (asked 1_100.) asks_to_look_up;
  assert_that (asked 900.) as_it_is

let without_its_probes : Effects.measurements =
  { seq = 2; t_ms = 7_100.; probes = [] }

let test_what_changes_nothing _ =
  let after event =
    let t = on_the_way () in
    shown t (grass 7_000.);
    t.level <- Leveller.on t.level event;
    wish t 7_200.
  in
  assert_that (after (Picture without_its_probes)) asks_to_look_up;
  assert_that (after (Battle_began 7_100.)) asks_to_look_up

let test_no_grass_in_the_newest_picture _ =
  let t = on_the_way () in
  shown t (grass 7_000.);
  shown t { at_ms = 7_100.; edge_row = None; tilt = None };
  assert_that (wish t 7_200.) as_it_is

(* {1 As a source's camera} *)

let test_as_a_camera _ =
  let camera =
    Leveller.camera
      (Leveller.make ~picture:Far_view_picture.picture ~when_lost:Level)
  in
  assert_that camera.probes
    (equal_to (Sv_readers.Grass_edge.probes ~picture:Far_view_picture.picture));
  let grass_at at_ms (camera : Sv_dodging.Way_source.camera) =
    camera.on (Picture (Far_view_picture.shows ~at_ms ~edge_row:(Some 0.)))
  in
  let asked (camera : Sv_dodging.Way_source.camera) t_ms =
    camera.wish
      (estimate [ move 200_000 ])
      ~on_level_ground:(fun ~t_ms:_ -> true)
      ~downhill:false ~t_ms ~start_ms:(t_ms +. swap_ms)
  in
  let first, camera = asked (grass_at 1_000. camera) 1_100. in
  assert_that first asks_to_look_up;
  let again, _ = asked (grass_at 1_200. camera) 1_300. in
  assert_that again as_it_is

let test_a_battle_levels_it _ =
  let t = on_the_way () in
  shown t (grass 7_000.);
  t.estimate := Estimate.battle_over !(t.estimate) ~t_ms:8_900.;
  t.level <- Leveller.on t.level (Fled 8_900.);
  assert_that (wish t 8_900.) as_it_is;
  shown t (grass ~row:mid 9_500.);
  assert_that (wish t 9_600.) as_it_is

(* {1 Down a slope} *)

let fled_at t t_ms =
  t.estimate := Estimate.battle_over !(t.estimate) ~t_ms;
  t.level <- Leveller.on t.level (Fled t_ms)

(* What it wishes every 100 ms, for so long after a flee, each tilt sent. *)
let tilts_after_a_flee ~downhill ~for_ms =
  let t = on_the_way ~downhill ~opening:[ move 1_000 ] () in
  fled_at t 9_000.;
  let ask i =
    let t_ms = 9_000. +. float_of_int (i * 100) in
    let from_ms = t_ms +. swap_ms in
    match wish t t_ms with
    | As_it_is -> None
    | Tilt { by; _ } as wished ->
        let moves =
          Sticks.tilted Sv_motion.Motion.on_foot wished [ move 4_000 ]
        in
        t.estimate :=
          Estimate.sent !(t.estimate) { asked_ms = t_ms; from_ms; moves };
        Some (from_ms, by)
  in
  let tilts = List.init (for_ms / 100) ask |> List.filter_map Fun.id in
  (tilts, Estimate.tilt !(t.estimate) ~t_ms:(9_000. +. float_of_int for_ms))

(* A camera raised flat on a downhill slope is brought back down to
   [usual_tilt], keeping the slope's horizon in view without hiding Pokémon. *)
let test_down_again_after_a_battle_on_a_slope _ =
  let t = on_the_way ~downhill:true ~opening:[ move 1_000 ] () in
  t.estimate := Estimate.tilt_read !(t.estimate) ~taken_ms:8_900. 0.;
  let ask i =
    let t_ms = 9_000. +. float_of_int (i * 100) in
    let from_ms = t_ms +. swap_ms in
    match wish t t_ms with
    | As_it_is -> None
    | Tilt { by; _ } as wished ->
        let moves =
          Sticks.tilted Sv_motion.Motion.on_foot wished [ move 4_000 ]
        in
        t.estimate :=
          Estimate.sent !(t.estimate) { asked_ms = t_ms; from_ms; moves };
        Some (from_ms, by)
  in
  let tilts = List.init 80 ask |> List.filter_map Fun.id in
  let looks_down = Estimate.tilt !(t.estimate) ~t_ms:17_000. in
  List.iter (fun (_, by) -> assert_that by (gt (module Float_ord) 0.)) tilts;
  assert_that (List.length tilts) (le (module Int_ord) 4);
  assert_that looks_down (gt (module Float_ord) 18.);
  assert_that looks_down (le (module Float_ord) Estimate.usual_tilt)

let test_left_level_after_a_battle_elsewhere _ =
  let tilts, _ = tilts_after_a_flee ~downhill:false ~for_ms:8_000 in
  assert_that tilts is_empty

(* The horizon at the picture's top has a level walk look up. *)
let test_never_up_on_a_slope _ =
  let t = on_the_way ~downhill:true ~on_level_ground:(fun ~t_ms:_ -> true) () in
  shown t (grass ~tilt:36. 1_000.);
  assert_that (wish t 1_100.) as_it_is

let test_an_old_picture_tells_nothing _ =
  let asked t_ms =
    let t = on_the_way () in
    shown t (grass 7_000.);
    wish t t_ms
  in
  assert_that (asked 9_500.) asks_to_look_up;
  assert_that (asked 9_600.) as_it_is

(* {1 Over bare ground, as a riverbed at the foot of a slope} *)

let bare at_ms = { at_ms; edge_row = None; tilt = None }

(* Its tilts, by when they start, over bare ground from 1 s on: a lowered
   camera, on ground known to be level from [level_from_ms] on. *)
let tilts_over_bare_ground ?(grass_at = []) ~level_from_ms ~until_ms () =
  let on_level_ground ~t_ms = t_ms >= level_from_ms in
  let t = on_the_way ~on_level_ground ~opening:[ move 1_000 ] () in
  let ask i =
    let t_ms = 1_000. +. float_of_int (i * 100) in
    shown t (if List.mem t_ms grass_at then grass ~row:mid t_ms else bare t_ms);
    match wish t t_ms with
    | As_it_is -> None
    | Tilt { by; _ } as wished ->
        let from_ms = t_ms +. swap_ms in
        let moves =
          Sticks.tilted Sv_motion.Motion.on_foot wished [ move 4_000 ]
        in
        t.estimate :=
          Estimate.sent !(t.estimate) { asked_ms = t_ms; from_ms; moves };
        Some (from_ms, by)
  in
  let asked = List.init ((until_ms - 1_000) / 100) ask in
  ( List.filter_map Fun.id asked,
    Estimate.tilt !(t.estimate) ~t_ms:(float_of_int until_ms) )

let test_level_soon_after_the_slope _ =
  let tilts, looks_down =
    tilts_over_bare_ground ~level_from_ms:3_000. ~until_ms:11_000 ()
  in
  assert_that (fst (List.hd tilts)) (float_equal (3_000. +. swap_ms));
  List.iter (fun (_, by) -> assert_that by (lt (module Float_ord) 0.)) tilts;
  assert_that looks_down (is_between (module Float_ord) ~low:(-1.) ~high:6.)

let test_bare_ground_that_may_slope _ =
  let tilts, _ =
    tilts_over_bare_ground ~level_from_ms:Float.infinity ~until_ms:9_000 ()
  in
  assert_that tilts is_empty

(* Grass that ends mid-picture asks for nothing, nor does a picture or two
   between that miss it. *)
let test_a_missed_reading_is_not_bare_ground _ =
  let grass_at =
    List.init 80 (fun i -> 1_000. +. float_of_int (i * 100))
    |> List.filteri (fun i _ -> i mod 3 = 0)
  in
  let tilts, _ =
    tilts_over_bare_ground ~grass_at ~level_from_ms:0. ~until_ms:9_000 ()
  in
  assert_that tilts is_empty

(* Bare pictures taken at these times, on level ground. *)
let after_bare_pictures
    ?(t = on_the_way ~on_level_ground:(fun ~t_ms:_ -> true) ()) times =
  List.iter (fun at_ms -> shown t (bare at_ms)) times;
  t

let test_old_bare_pictures_tell_nothing _ =
  let asked ~after:times t_ms = wish (after_bare_pictures times) t_ms in
  let in_a_row = [ 1_000.; 1_300.; 1_600. ] in
  assert_that (asked ~after:in_a_row 1_700.) asks_to_look_up;
  assert_that (asked ~after:in_a_row 2_100.) as_it_is;
  assert_that (asked ~after:[ 1_000. ] 11_000.) as_it_is

(* One before and one after a stretch without pictures are not in a row. *)
let test_bare_pictures_far_apart _ =
  let t = after_bare_pictures [ 1_000.; 9_000. ] in
  assert_that (wish t 9_100.) as_it_is;
  let t = after_bare_pictures ~t [ 9_300.; 9_600. ] in
  assert_that (wish t 9_700.) asks_to_look_up

(* A battle leaves the camera above a lowered one, yet not level. *)
let test_bare_ground_after_a_battle _ =
  let t = on_the_way ~on_level_ground:(fun ~t_ms:_ -> true) () in
  fled_at t 9_000.;
  let t = after_bare_pictures ~t [ 9_100.; 9_400. ] in
  assert_that (wish t 9_500.) as_it_is;
  let t = after_bare_pictures ~t [ 9_700. ] in
  assert_that (wish t 9_800.) asks_to_look_up

let () =
  run_test_tt_main
    ("camera leveller"
    >::: [
           "only grass" >:: test_only_grass;
           "level ground after the river" >:: test_level_ground_after_the_river;
           "down the slope and over its bank"
           >:: asks_nothing "down the slope and over its bank to the river";
           "level" >:: asks_nothing "level after the river";
           "from the start down the slope"
           >:: asks_nothing "from the start down the slope";
           "from the start down the slope, places read late"
           >:: asks_nothing "from the start down the slope, places read late";
           "waits while places are read" >:: test_waits_while_places_are_read;
           "rests between pushes" >:: test_rests_between_pushes;
           "what was sent counts" >:: test_what_was_sent_counts;
           "all pushes count that it does not show"
           >:: test_all_pushes_count_that_it_does_not_show;
           "grass to the top, by the tilt" >:: test_grass_to_the_top_by_the_tilt;
           "down again" >:: test_down_again;
           "from no lower than a lowered camera"
           >:: test_from_no_lower_than_a_lowered_camera;
           "a push from below a lowered camera"
           >:: test_a_push_from_below_a_lowered_camera;
           "lost by the time it is asked" >:: test_lost_by_the_time_it_is_asked;
           "lost where the ground may slope"
           >:: test_lost_where_the_ground_may_slope;
           "rests through a battle" >:: test_rests_through_a_battle;
           "level where the picture was taken"
           >:: test_level_where_the_picture_was_taken;
           "what changes nothing" >:: test_what_changes_nothing;
           "no grass in the newest picture"
           >:: test_no_grass_in_the_newest_picture;
           "as a camera" >:: test_as_a_camera;
           "a battle levels it" >:: test_a_battle_levels_it;
           "down again after a battle on a slope"
           >:: test_down_again_after_a_battle_on_a_slope;
           "left level after a battle elsewhere"
           >:: test_left_level_after_a_battle_elsewhere;
           "never up on a slope" >:: test_never_up_on_a_slope;
           "an old picture" >:: test_an_old_picture_tells_nothing;
           "level soon after the slope" >:: test_level_soon_after_the_slope;
           "bare ground that may slope" >:: test_bare_ground_that_may_slope;
           "a missed reading" >:: test_a_missed_reading_is_not_bare_ground;
           "old bare pictures" >:: test_old_bare_pictures_tell_nothing;
           "bare pictures far apart" >:: test_bare_pictures_far_apart;
           "bare ground after a battle" >:: test_bare_ground_after_a_battle;
         ])
