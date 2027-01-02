(* Sv_dodging.Leg_way: what a walk led by its legs answers, picture by picture. *)
open OUnit2
open Matchers
open Led_by_legs
module Plane = Sv_overworld_sim.Sim_geometry

let on_grass_again : Legs.until = On_ground { ground = Grass; after = None }
let over_there = leg "over there" ~toward:(To "tree") on_grass_again
let to_the_huts = leg "to the huts" ~toward:(To "huts") (Scene Dialog)
let two_legs = route ~landmarks:[ "tree"; "huts" ] [ over_there; to_the_huts ]

(* {1 What it is asked} *)

let nothing : Shown.t =
  {
    at_ms = 0.;
    camera = 0.;
    ground = Some Bare;
    sights = [];
    walls = { on_left = None; on_right = None };
    riverbed = None;
    near = None;
    gained = None;
  }

let sees name heading : Shown.sight =
  { landmark = name; left = heading -. 2.; right = heading +. 2. }

let tree_at heading = { nothing with sights = [ sees "tree" heading ] }

(* Over the first leg's end, the huts there. *)
let grass_and_huts_at heading =
  { nothing with ground = Some Grass; sights = [ sees "huts" heading ] }

(* Its answer at this time, a picture 0.3 s old showing this. *)
let sees_at ?batches t t_ms (look : Shown.t) =
  t.shown := Some (fun _ -> { look with at_ms = t_ms -. 300. });
  ask ?batches t t_ms

let every_100_ms ~from_ms ~to_ms =
  List.init
    (int_of_float ((to_ms -. from_ms) /. 100.) + 1)
    (fun i -> from_ms +. (100. *. float_of_int i))

(* Its answers to the same view at each of these times. *)
let answers ?batches t times look =
  List.map (fun t_ms -> sees_at ?batches t t_ms look) times

(* The same with the camera where it led at the time before. *)
let answers_ahead ?batches t times look =
  let answer t_ms =
    let course = t.source.course !(t.estimate) ~t_ms in
    sees_at ?batches t t_ms
      { look with camera = Option.value course ~default:0. }
  in
  List.map answer times

(* The same with every stretch it gives taken, and all that was sent then. *)
let taken_as t times look_at =
  let sent = ref running in
  let answer t_ms =
    let answer = sees_at ~batches:!sent t t_ms (look_at t_ms) in
    let take run =
      let { moves; worked_out } = laid t run in
      sent := !sent @ [ batch ~from_ms:worked_out.start_ms moves ]
    in
    (match answer with Source.Run run -> take run | _ -> ());
    answer
  in
  let answers = List.map answer times in
  (answers, !sent)

let taken t times look = taken_as t times (fun _ -> look)

(* The heading of a straight path. *)
let leads (path : Sv_ways.Planned_path.t) =
  match List.rev path.points with
  | [] -> assert_failure "a path has points"
  | last :: _ ->
      Plane.heading_of { x = last.x -. path.from.x; y = last.y -. path.from.y }

let leads_to heading = path (field leads (float_equal ~epsilon:0.5 heading))

let runs answers =
  List.filter (function Source.Run _ -> true | _ -> false) answers

(* {1 Where it runs} *)

let sets_off_to_the_side _ =
  let to_the go =
    opening_path (route [ { to_the_huts with go; toward = None } ])
  in
  assert_that (leads (to_the Ahead)) (float_equal ~epsilon:0.5 0.);
  assert_that (leads (to_the (To_the Right))) (float_equal ~epsilon:0.5 90.);
  assert_that (leads (to_the (To_the Left))) (float_equal ~epsilon:0.5 (-90.))

let runs_to_what_the_leg_names _ =
  let t = lead two_legs in
  nothing_new (sees_at t 1_000. nothing);
  let turns = runs (answers t [ 1_100.; 1_200.; 1_300. ] (tree_at 20.)) in
  assert_that turns (elements_are [ leads_to 20. ])

let a_small_turn_waits _ =
  let turns_for heading =
    let times = every_100_ms ~from_ms:1_000. ~to_ms:3_000. in
    runs (fst (taken (lead two_legs) times (tree_at heading)))
  in
  assert_that (turns_for 4.) is_empty;
  assert_that (turns_for 6.) (elements_are [ leads_to 6. ]);
  assert_that (turns_for 60.) (elements_are [ leads_to 60. ])

(* Rock straight ahead with its right end near, and open ground on its right. *)
let rock_ahead ~at_ms : Shown.near =
  let way i : Sv_ground_shape.Ways_ahead.way =
    let turn = (float_of_int i *. 5.) -. 60. in
    if turn <= 10. then { turn; found = Blocked; at = 1.5 }
    else { turn; found = Clear; at = 3.5 }
  in
  { at_ms; camera = 0.; ways = List.init 25 way; grass = 0. }

(* Clear ground on every side. *)
let open_ground ~at_ms : Shown.near =
  let way turn : Sv_ground_shape.Ways_ahead.way =
    { turn; found = Clear; at = 3.5 }
  in
  let ways = List.init 25 (fun i -> way ((float_of_int i *. 5.) -. 60.)) in
  { at_ms; camera = 0.; ways; grass = 0. }

(* Held by a rock for 25 s of running: back, a look to its left, ahead and to its
   right, then on. The wall seen behind meanwhile does not lead it. *)
let gets_out_when_held _ =
  let held = { nothing with gained = Some 2. } in
  let along = route [ leg "along" ~left:Wall on_grass_again ] in
  let by_wall (look : Shown.t) heading =
    { look with walls = { look.walls with on_left = Some heading } }
  in
  let wall_behind t_ms =
    if t_ms < 25_000. then by_wall held 0.
    else if t_ms > 28_000. && t_ms < 31_000. then
      by_wall { held with camera = 180. } 160.
    else held
  in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:40_000. in
  let headings look_at =
    let to_ = function
      | Source.Run { stretch = Path path; _ } -> Some (leads path)
      | _ -> None
    in
    let once kept heading =
      match kept with
      | last :: _ when Float.abs (last -. heading) < 1. -> kept
      | _ -> heading :: kept
    in
    fst (taken_as (lead along) times look_at)
    |> List.filter_map to_ |> List.fold_left once [] |> List.rev
  in
  let deg = float_equal ~epsilon:0.5 in
  let back = matching (fun heading -> Some (Float.abs heading)) (deg 180.) in
  let out_and_on = elements_are [ back; deg (-90.); deg 0.; deg 90.; deg 0. ] in
  assert_that (headings (fun _ -> held)) out_and_on;
  assert_that (headings wall_behind) out_and_on

(* A tree seen behind while backing out of a rock does not pull the leg back
   the way it came. *)
let landmark_behind_while_backing_out_does_not_lead _ =
  let held = { nothing with gained = Some 2. } in
  let tree_behind t_ms =
    if t_ms > 28_000. && t_ms < 31_000. then
      { (tree_at (-150.)) with camera = -155.; gained = Some 2. }
    else held
  in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:40_000. in
  let to_ = function
    | Source.Run { stretch = Path path; _ } -> Some (leads path)
    | _ -> None
  in
  let once kept heading =
    match kept with
    | last :: _ when Float.abs (last -. heading) < 1. -> kept
    | _ -> heading :: kept
  in
  let headings =
    fst (taken_as (lead two_legs) times tree_behind)
    |> List.filter_map to_ |> List.fold_left once [] |> List.rev
  in
  let deg = float_equal ~epsilon:0.5 in
  assert_that headings
    (elements_are
       [ deg 50.; deg (-130.); deg (-40.); deg 50.; deg 140.; deg 50. ])

(* Running back up the slope, the river is on his right. *)
let sides_swap_on_the_way_back _ =
  let held ?(camera = 0.) () = { nothing with gained = Some 2.; camera } in
  let named : Legs.beside = { left = Some River; right = Some Wall } in
  let slope =
    { over_there with toward = None; slope = Some Down; beside = named }
  in
  let after ?camera to_ms =
    let t = lead (route [ slope ]) in
    let times = every_100_ms ~from_ms:1_000. ~to_ms in
    ignore (taken t times (held ?camera ()) : Source.answer list * _);
    (t.source.downhill, t.source.beside)
  in
  assert_that (after 20_000.) (equal_to (true, named));
  assert_that (after 28_000.) (equal_to (false, named));
  assert_that
    (after ~camera:165. 28_000.)
    (equal_to (false, { Legs.left = Some Wall; right = Some River }))

(* A turn right about on the run swings wide: over a ledge beside him. *)
let runs_back_at_once_when_held _ =
  let held = { nothing with gained = Some 2. } in
  let camera times look =
    let camera_of = function
      | Source.Run { stretch = Path path; _ } -> Some path.camera
      | _ -> None
    in
    fst (taken (lead two_legs) times look) |> List.filter_map camera_of
  in
  let on_the_way = camera [ 1_000.; 1_100.; 1_200. ] (tree_at 20.) in
  assert_that on_the_way (elements_are [ equal_to Sv_ways.Planned_path.Turns ]);
  let times = every_100_ms ~from_ms:1_000. ~to_ms:26_500. in
  let last = List.rev (camera times held) in
  assert_that (List.hd last) (equal_to Sv_ways.Planned_path.Follows)

let runs_back_to_its_wall _ =
  let turns_by right =
    let along = leg "along" ?right on_grass_again in
    let t = lead (route [ along ]) in
    let look t_ms =
      let walls : Shown.walls = { on_left = None; on_right = Some (-3.) } in
      let near = Some (open_ground ~at_ms:(t_ms -. 400.)) in
      sees_at t t_ms { nothing with walls; near }
    in
    runs (List.map look (every_100_ms ~from_ms:1_000. ~to_ms:2_600.))
  in
  let turns = turns_by (Some Legs.Wall) in
  assert_that turns (not_ is_empty);
  assert_that
    (List.hd (List.rev turns))
    (path (field leads (float_equal ~epsilon:1. 12.)));
  assert_that (turns_by None) is_empty

let runs_round_a_rock_and_on _ =
  let t = lead two_legs in
  let turns = runs (answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 0.)) in
  assert_that turns is_empty;
  let beside t_ms =
    { (tree_at 0.) with near = Some (rock_ahead ~at_ms:(t_ms -. 400.)) }
  in
  nothing_new (sees_at t 1_300. (beside 1_300.));
  let turning, sent = taken t [ 1_500. ] (beside 1_500.) in
  assert_that turning (elements_are [ leads_to 20. ]);
  let past = every_100_ms ~from_ms:1_900. ~to_ms:3_500. in
  let turns = runs (answers ~batches:sent t past (tree_at 0.)) in
  assert_that (List.hd (List.rev turns)) (leads_to 0.)

(* Its course, which the log tells, and the run after a flee. *)
let its_course_and_a_flee_are_round_the_rock _ =
  let t = lead two_legs in
  let beside t_ms =
    { (tree_at 0.) with near = Some (rock_ahead ~at_ms:(t_ms -. 400.)) }
  in
  let look t_ms = ignore (sees_at t t_ms (beside t_ms) : Source.answer) in
  List.iter look [ 1_000.; 1_200.; 1_400. ];
  assert_that
    (t.source.course !(t.estimate) ~t_ms:1_500.)
    (is_some_and (float_equal ~epsilon:0.5 20.));
  nothing_new (path_on t (Battle_began 1_600.));
  assert_that (path_on t (Fled 5_000.)) (leads_to 20.)

(* On open ground, its wall ahead, a little to the left. *)
let strayed_from_its_wall ~t_ms : Shown.t =
  {
    nothing with
    walls = { on_left = None; on_right = Some (-3.) };
    near = Some (open_ground ~at_ms:(t_ms -. 400.));
  }

let turns_to_its_wall t =
  let look t_ms =
    ignore (sees_at t t_ms (strayed_from_its_wall ~t_ms) : Source.answer)
  in
  List.iter look (every_100_ms ~from_ms:1_000. ~to_ms:2_600.)

let along_a_wall = leg "along" ~right:Legs.Wall on_grass_again

let the_next_leg_goes_on_as_it_was_led _ =
  let t = lead (route [ along_a_wall; leg "on" (Scene Dialog) ]) in
  turns_to_its_wall t;
  let course t_ms = t.source.course !(t.estimate) ~t_ms in
  let turned = course 2_600. in
  let look t_ms =
    ignore
      (sees_at t t_ms { (strayed_from_its_wall ~t_ms) with ground = Some Grass }
        : Source.answer)
  in
  List.iter look (every_100_ms ~from_ms:2_700. ~to_ms:3_700.);
  let is_led = is_some_and (float_equal ~epsilon:3. 12.) in
  assert_that turned is_led;
  assert_that (course 3_700.) is_led

(* Rock ahead, open from 15 degrees on the left and from 20 on the right: the
   left is nearer the leg's heading, the right nearer the one toward its wall. *)
let goes_round_a_rock_on_its_walls_side _ =
  let open_at turn = turn <= -15. || turn >= 20. in
  let rock t_ms : Shown.near =
    let way i : Sv_ground_shape.Ways_ahead.way =
      let turn = (float_of_int i *. 5.) -. 60. in
      if open_at turn then { turn; found = Clear; at = 3.5 }
      else { turn; found = Blocked; at = 1.5 }
    in
    { at_ms = t_ms -. 400.; camera = 0.; ways = List.init 25 way; grass = 0. }
  in
  let course_after before =
    let t = lead (route [ along_a_wall ]) in
    before t;
    let look t_ms =
      ignore
        (sees_at t t_ms { nothing with near = Some (rock t_ms) }
          : Source.answer)
    in
    List.iter look [ 2_700.; 2_900. ];
    t.source.course !(t.estimate) ~t_ms:2_900.
  in
  assert_that (course_after ignore)
    (is_some_and (float_equal ~epsilon:0.5 (-20.)));
  assert_that
    (course_after turns_to_its_wall)
    (is_some_and (gt (module Float_ord) 19.))

(* Until the new sticks are under way a picture still shows the old ones. *)
let one_turn_at_a_time _ =
  let t = lead two_legs in
  let turns = runs (answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 20.)) in
  assert_that turns (size_is 1);
  List.iter nothing_new (answers t [ 1_300.; 1_400.; 1_500. ] (tree_at 60.))

(* The turn begins at 1.55 s if it is taken, which shows by 1.9 s. *)
let a_turn_not_taken_is_given_again _ =
  let t = lead two_legs in
  let first = answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 20.) in
  assert_that (runs first) (elements_are [ leads_to 20. ]);
  nothing_new (sees_at t 1_800. (tree_at 20.));
  assert_that (sees_at t 1_900. (tree_at 20.)) (leads_to 20.)

(* Turned aside since, the walk will not be where the turn begins. *)
let a_turn_from_elsewhere_is_not_waited_for _ =
  let t = lead two_legs in
  let first = answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 20.) in
  assert_that (runs first) (elements_are [ leads_to 20. ]);
  let aside = { (ahead 30_000) with x = 1.; y = 0. } in
  let batches = running @ [ batch ~from_ms:1_200. [ aside ] ] in
  assert_that (sees_at t ~batches 1_300. (tree_at 20.)) (leads_to 20.)

let runs_on_as_the_sticks_run_out _ =
  let t = lead two_legs in
  let batches = [ batch [ ahead 3_000 ] ] in
  nothing_new (sees_at t ~batches 1_500. nothing);
  assert_that (sees_at t ~batches 2_700. nothing) (leads_to 0.)

(* From 178 degrees to -178 is a turn of 4. *)
let a_small_turn_across_the_back_waits _ =
  let t = lead two_legs in
  let turning = every_100_ms ~from_ms:1_000. ~to_ms:8_000. in
  let _, sent = taken t turning (tree_at 178.) in
  let batches = sent @ [ batch ~from_ms:8_000. [ ahead 30_000 ] ] in
  let turns_for heading ~from_ms =
    let times = every_100_ms ~from_ms ~to_ms:(from_ms +. 2_000.) in
    runs (answers t ~batches times (tree_at heading))
  in
  assert_that (turns_for 178. ~from_ms:9_000.) is_empty;
  assert_that (turns_for (-178.) ~from_ms:12_000.) is_empty

let its_course_is_where_the_leg_leads _ =
  let t = lead two_legs in
  ignore
    (answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 20.) : Source.answer list);
  assert_that
    (t.source.course !(t.estimate) ~t_ms:1_300.)
    (is_some_and (float_equal ~epsilon:0.5 20.))

let is_level_unless_the_leg_warns_of_a_slope _ =
  let on_level_ground slope =
    let leg = { over_there with slope } in
    let t = lead (route ~landmarks:[ "tree"; "huts" ] [ leg; to_the_huts ]) in
    ignore (answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 0.));
    t.source.on_level_ground !(t.estimate) ~t_ms:1_300.
  in
  assert_that
    (List.map on_level_ground [ None; Some Down; Some Up ])
    (elements_are [ equal_to true; equal_to false; equal_to false ])

let is_level_again_after_the_slope _ =
  let slope = { over_there with toward = None; slope = Some Down } in
  let t = lead (route ~landmarks:[ "huts" ] [ slope; to_the_huts ]) in
  let level () = t.source.on_level_ground !(t.estimate) ~t_ms:2_000. in
  let before = (level (), t.source.downhill) in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  ignore (answers t times (grass_and_huts_at 0.));
  assert_that before (equal_to (false, true));
  assert_that (level (), t.source.downhill) (equal_to (true, false))

let is_downhill_while_the_leg_warns_of_it _ =
  let downhill slope =
    let leg = { over_there with slope } in
    (lead (route ~landmarks:[ "tree"; "huts" ] [ leg; to_the_huts ])).source
      .downhill
  in
  assert_that
    (List.map downhill [ None; Some Down; Some Up ])
    (elements_are [ equal_to false; equal_to true; equal_to false ])

(* No leg is left to say so. *)
let is_not_said_to_be_level_once_over _ =
  let t = lead (route [ { over_there with toward = None } ]) in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  let level () = t.source.on_level_ground !(t.estimate) ~t_ms:2_000. in
  let before = level () in
  ignore (answers t times (grass_and_huts_at 0.));
  assert_that (before, level ()) (equal_to (true, false))

let what_lies_beside_is_the_legs _ =
  let named : Legs.beside = { left = Some River; right = Some Wall } in
  let slope = { over_there with toward = None; beside = named } in
  let walled : Legs.beside = { left = Some Wall; right = None } in
  let last = { to_the_huts with beside = walled } in
  let t = lead (route ~landmarks:[ "huts" ] [ slope; last ]) in
  let before = t.source.beside in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  ignore (answers t times (grass_and_huts_at 0.));
  assert_that before (equal_to named);
  assert_that t.source.beside (equal_to walled)

let a_wall_that_is_not_close_is_left_out _ =
  let named : Legs.beside = { left = Some River; right = Some Wall } in
  let slope = { over_there with toward = None; beside = named } in
  let t = lead (route [ slope ]) in
  let goes_on i : Sv_ground_shape.Ways_ahead.way =
    { turn = 30. +. (5. *. float_of_int i); found = Clear; at = 3. }
  in
  let ways = List.init 7 goes_on in
  let near : Shown.near = { at_ms = 900.; camera = 0.; ways; grass = 1. } in
  let look = { nothing with ground = Some Grass; near = Some near } in
  ignore (sees_at t 1_000. look);
  assert_that t.source.beside (equal_to { named with right = None })

(* {1 Which leg} *)

let the_next_leg_leads_on _ =
  let t = lead two_legs in
  let over = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  let turns = runs (answers t over (grass_and_huts_at (-30.))) in
  assert_that turns (not_ is_empty);
  assert_that (List.rev turns |> List.hd) (leads_to (-30.))

(* The huts show for so long on the first leg, at 30 degrees to the left, and are
   out of view from its end on: where the leg to them, on the left, begins. *)
let to_huts_seen_early ~gone_ms =
  let to_the_left = { to_the_huts with go = To_the Left } in
  let t =
    lead (route ~landmarks:[ "tree"; "huts" ] [ over_there; to_the_left ])
  in
  let early = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  ignore (answers t early { nothing with sights = [ sees "huts" (-30.) ] });
  let from_ms = 2_100. +. gone_ms in
  let over = every_100_ms ~from_ms ~to_ms:(from_ms +. 1_000.) in
  let turns = runs (answers t over { nothing with ground = Some Grass }) in
  assert_that turns (not_ is_empty);
  List.hd (List.rev turns)

let begins_to_what_was_seen_early _ =
  assert_that (to_huts_seen_early ~gone_ms:0.) (leads_to (-30.));
  assert_that (to_huts_seen_early ~gone_ms:7_000.) (leads_to (-30.))

(* The huts of the second leg are not the tree of the third. *)
let what_was_seen_is_of_one_leg _ =
  let to_the_left leg = { leg with Legs.go = To_the Left } in
  let huts = { to_the_huts with until = over_there.until } in
  let tree = leg "the tree again" ~toward:(To "tree") (Scene Dialog) in
  let legs = [ over_there; huts; to_the_left tree ] in
  let t = lead (route ~landmarks:[ "tree"; "huts" ] legs) in
  let view from_ms to_ms = answers t (every_100_ms ~from_ms ~to_ms) in
  let grass = { nothing with ground = Some Grass } in
  ignore (view 1_000. 2_000. { nothing with sights = [ sees "huts" (-30.) ] });
  ignore (view 2_100. 3_100. grass);
  ignore (view 3_200. 4_200. nothing);
  let turns = runs (view 4_300. 6_300. grass) in
  assert_that turns (not_ is_empty);
  assert_that (List.hd (List.rev turns)) (leads_to (-80.))

let seen_long_ago_does_not_count _ =
  assert_that (to_huts_seen_early ~gone_ms:12_000.) (leads_to (-50.))

(* After a Passed leg, a second landmark off to the side during the hold frames
   must not skew the next leg's left turn away from the camera's real course. *)
let left_after_passed_uses_camera _ =
  let past_tree =
    leg "past tree"
      ~toward:(Pass { landmark = "tree"; on = Right })
      (Passed "tree")
  in
  let to_left_huts =
    leg "huts" ~go:(To_the Left) ~toward:(To "huts") (Scene Dialog)
  in
  let t =
    lead (route ~landmarks:[ "tree"; "huts" ] [ past_tree; to_left_huts ])
  in
  let approach =
    {
      nothing with
      camera = 0.;
      sights = [ { landmark = "tree"; left = -4.; right = 4. } ];
    }
  in
  let passing =
    {
      nothing with
      camera = 0.;
      sights = [ { landmark = "tree"; left = 16.; right = 24. } ];
    }
  in
  ignore (answers t (every_100_ms ~from_ms:1_000. ~to_ms:1_200.) approach);
  ignore (answers t (every_100_ms ~from_ms:1_300. ~to_ms:1_500.) passing);
  let other_tree =
    { nothing with camera = -20.; sights = [ sees "tree" (-22.) ] }
  in
  let turns =
    runs (answers t (every_100_ms ~from_ms:1_600. ~to_ms:3_000.) other_tree)
  in
  assert_that (List.hd (List.rev turns)) (leads_to (-50.))

(* The camera is at 40 degrees as the first leg ends, which led at 0. *)
let left_is_from_where_it_was_led _ =
  let to_the_left = leg "left" ~go:(To_the Left) (Scene Dialog) in
  let t = lead (route ~landmarks:[ "tree" ] [ over_there; to_the_left ]) in
  let over = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  let look = { nothing with ground = Some Grass; camera = 40. } in
  assert_that
    (List.rev (runs (answers t over look)) |> List.hd)
    (leads_to (-90.))

(* What to give as [asked], and the legs it was given, one after the other. *)
let asked_for () =
  let legs = ref [] in
  let asked (leg : Legs.leg) =
    if List.nth_opt !legs 0 <> Some leg.name then legs := leg.name :: !legs
  in
  (asked, fun () -> List.rev !legs)

let asks_for_the_leg_it_is_on _ =
  let asked, legs = asked_for () in
  let t = lead ~asked two_legs in
  let over = every_100_ms ~from_ms:1_000. ~to_ms:2_500. in
  ignore (answers t over (grass_and_huts_at 0.));
  let name = equal_to ~printer:Fun.id in
  assert_that (legs ()) (elements_are [ name "over there"; name "to the huts" ])

(* One picture alone may be wrong, however often it is given. *)
let the_same_picture_counts_once _ =
  let t = lead two_legs in
  t.shown := Some (fun _ -> { (tree_at 20.) with at_ms = 700. });
  let again = every_100_ms ~from_ms:1_000. ~to_ms:3_000. in
  assert_that (runs (List.map (ask t) again)) is_empty

let is_at_its_end_after_the_last_leg _ =
  let t = lead (route [ { over_there with toward = None } ]) in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:2_000. in
  let last = answers t times (grass_and_huts_at 0.) |> List.rev |> List.hd in
  is_at_the_end last;
  is_at_the_end (path_on t (Fled 2_100.))

(* {1 A leg that does not end} *)

let long = [ batch [ ahead 400_000 ] ]
let given_up = List.filter (function Source.Give_up _ -> true | _ -> false)

let gives_up_by_the_legs_name _ =
  let t = lead two_legs in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:122_000. in
  let kept, late = List.partition (fun t_ms -> t_ms <= 120_900.) times in
  assert_that (given_up (answers t ~batches:long kept (tree_at 0.))) is_empty;
  let last = List.rev (answers t ~batches:long late (tree_at 0.)) |> List.hd in
  assert_that last
    (gives_up
       (all_of [ contains_substring "over there"; contains_substring "120 s" ]))

let is_given_up_at t ~batches t_ms =
  assert_that (given_up [ ask ~batches t (t_ms -. 1_000.) ]) is_empty;
  assert_that (given_up [ ask ~batches t t_ms ]) (size_is 1)

let gives_up_with_nothing_read _ =
  let t = lead two_legs in
  ignore (ask ~batches:long t 1_000. : Source.answer);
  is_given_up_at t ~batches:long 121_100.

let gives_up_with_pictures_far_apart _ =
  let t = lead two_legs in
  let times = List.init 171 (fun i -> 1_000. +. (700. *. float_of_int i)) in
  let all = answers t ~batches:long times (tree_at 0.) in
  assert_that (given_up all) is_empty;
  is_given_up_at t ~batches:long 121_100.

(* A minute on the leg, seventy seconds of battle, and a minute more. *)
let a_battle_is_not_counted _ =
  let t = lead two_legs in
  let before = every_100_ms ~from_ms:1_000. ~to_ms:61_000. in
  ignore (answers t ~batches:long before (tree_at 0.) : Source.answer list);
  nothing_new (path_on t ~batches:long (Battle_began 61_000.));
  ignore (path_on t ~batches:long (Fled 131_000.) : Source.answer);
  is_given_up_at t ~batches:long 191_100.

let each_leg_has_its_own_two_minutes _ =
  let t = lead two_legs in
  let first = every_100_ms ~from_ms:1_000. ~to_ms:80_000. in
  let second = every_100_ms ~from_ms:80_100. ~to_ms:160_000. in
  let on_first = answers t ~batches:long first (tree_at 0.) in
  let on_second = answers t ~batches:long second (grass_and_huts_at 0.) in
  assert_that (given_up (on_first @ on_second)) is_empty

(* {1 A leg that ended too early} *)

let on_bare : Legs.until = On_ground { ground = Bare; after = None }

(* On bare ground from the start, so the first three legs end at once. *)
let ends_too_early ~asked =
  let first = leg "on" ~go:(To_the Right) on_bare in
  let second = leg "down" ~go:(To_the Right) on_bare in
  let third = leg "over" ~go:(To_the Right) on_bare in
  lead ~asked
    (route ~landmarks:[ "huts" ] [ first; second; third; to_the_huts ])

let goes_back_a_leg_then_two_then_three _ =
  let asked, legs = asked_for () in
  let t = ends_too_early ~asked in
  let times = every_100_ms ~from_ms:1_000. ~to_ms:65_000. in
  ignore (answers_ahead t times nothing);
  let huts = "to the huts" in
  let all = [ "on"; "down"; "over"; huts ] in
  let back = [ "over"; huts; "down"; "over"; huts ] @ all in
  assert_that (legs ())
    (elements_are (List.map (equal_to ~printer:Fun.id) (all @ back)))

(* On grass by then, the leg goes on, and to the side it went to before. *)
let runs_the_leg_again_from_its_heading _ =
  let t = ends_too_early ~asked:ignore in
  let bare = every_100_ms ~from_ms:1_000. ~to_ms:12_000. in
  ignore (answers_ahead t bare nothing);
  let on_grass = every_100_ms ~from_ms:12_100. ~to_ms:28_000. in
  let runs =
    runs (answers_ahead t on_grass { nothing with ground = Some Grass })
  in
  assert_that (List.hd (List.rev runs)) (leads_to (-90.))

(* The huts show for a second on the leg it went back to. *)
let goes_on_to_what_it_lost_once_it_shows _ =
  let asked, legs = asked_for () in
  let t = ends_too_early ~asked in
  let view from_ms to_ms = answers_ahead t (every_100_ms ~from_ms ~to_ms) in
  let grass = { nothing with ground = Some Grass } in
  ignore (view 1_000. 11_000. nothing);
  ignore (view 11_100. 20_000. grass);
  assert_that (List.hd (List.rev (legs ()))) (equal_to "over");
  let huts = { grass with sights = [ sees "huts" (-30.) ] } in
  let turns = runs (view 20_100. 21_000. huts) in
  assert_that (List.hd (List.rev (legs ()))) (equal_to "to the huts");
  assert_that (List.hd (List.rev turns)) (leads_to (-30.))

(* It finds the huts from the first leg, sees no door after them, and goes three
   legs back from there: to one it had not run again. *)
let goes_back_to_a_leg_it_skipped _ =
  let asked, legs = asked_for () in
  let on name = leg name ~go:(To_the Right) on_bare in
  let to_ name landmark until = leg name ~toward:(To landmark) until in
  let t =
    lead ~asked
      (route
         ~landmarks:[ "tree"; "gate"; "huts"; "door" ]
         [
           on "on";
           on "down";
           to_ "over" "tree" (In_sight "gate");
           to_ "to the huts" "huts" on_grass_again;
           to_ "in" "door" (Scene Dialog);
         ])
  in
  let view from_ms to_ms look =
    ignore (answers_ahead t (every_100_ms ~from_ms ~to_ms) look)
  in
  let last_leg () = List.hd (List.rev (legs ())) in
  let showing (look : Shown.t) name = { look with sights = [ sees name 0. ] } in
  let grass = { nothing with ground = Some Grass } in
  view 1_000. 3_000. nothing;
  view 3_100. 4_500. (showing nothing "gate");
  view 4_600. 25_000. nothing;
  view 25_100. 45_000. grass;
  assert_that (last_leg ()) (equal_to ~printer:Fun.id "on");
  view 45_100. 47_000. (showing grass "huts");
  assert_that (last_leg ()) (equal_to ~printer:Fun.id "in");
  view 47_100. 75_000. grass;
  assert_that (last_leg ()) (equal_to ~printer:Fun.id "down")

(* It cannot go back over the river, so it stays on the leg past the tree. The
   huts end that leg, and the tree seen after them is behind him. *)
let a_leg_it_could_not_go_back_from_is_not_lost _ =
  let asked, legs = asked_for () in
  let over = leg "over" (On_ground { ground = Grass; after = Some Bare }) in
  let past = leg "past the tree" ~toward:(To "tree") (In_sight "huts") in
  let t =
    lead ~asked
      (route ~landmarks:[ "tree"; "huts" ] [ over; past; to_the_huts ])
  in
  let view from_ms to_ms look =
    ignore (answers_ahead t (every_100_ms ~from_ms ~to_ms) look);
    List.hd (List.rev (legs ()))
  in
  let grass = { nothing with ground = Some Grass } in
  let showing name = { grass with sights = [ sees name 0. ] } in
  ignore (view 1_000. 3_000. { nothing with ground = Some Bare });
  assert_that (view 3_100. 25_000. grass) (equal_to "past the tree");
  assert_that (view 25_100. 27_000. (showing "huts")) (equal_to "to the huts");
  assert_that (view 27_100. 29_000. (showing "tree")) (equal_to "to the huts")

let gives_up_after_three_times_back _ =
  let t = ends_too_early ~asked:ignore in
  let until from_ms to_ms = every_100_ms ~from_ms ~to_ms in
  let early = answers_ahead t ~batches:long (until 1_000. 65_000.) nothing in
  assert_that (given_up early) is_empty;
  let late = answers_ahead t ~batches:long (until 65_100. 85_000.) nothing in
  assert_that
    (List.hd (List.rev late))
    (gives_up (contains_substring "to the huts"))

(* {1 A battle} *)

let runs_at_once_after_a_flee _ =
  let t = lead two_legs in
  ignore
    (answers t [ 1_000.; 1_100.; 1_200. ] (tree_at 20.) : Source.answer list);
  nothing_new (path_on t (Battle_began 5_000.));
  assert_that (path_on t (Fled 9_000.)) (leads_to 20.)

let () =
  run_test_tt_main
    ("leg way"
    >::: [
           "it sets off to the leg's side" >:: sets_off_to_the_side;
           "it runs to what the leg names" >:: runs_to_what_the_leg_names;
           "a small turn waits" >:: a_small_turn_waits;
           "runs round a rock and on" >:: runs_round_a_rock_and_on;
           "runs back to its wall" >:: runs_back_to_its_wall;
           "its course and the run after a flee are round the rock"
           >:: its_course_and_a_flee_are_round_the_rock;
           "the next leg goes on as it was led"
           >:: the_next_leg_goes_on_as_it_was_led;
           "goes round a rock on its wall's side"
           >:: goes_round_a_rock_on_its_walls_side;
           "a small turn across the back waits"
           >:: a_small_turn_across_the_back_waits;
           "its course is where the leg leads"
           >:: its_course_is_where_the_leg_leads;
           "it is on level ground unless the leg warns of a slope"
           >:: is_level_unless_the_leg_warns_of_a_slope;
           "it is level again after the slope"
           >:: is_level_again_after_the_slope;
           "it is downhill while the leg warns of it"
           >:: is_downhill_while_the_leg_warns_of_it;
           "it is not said to be level once over"
           >:: is_not_said_to_be_level_once_over;
           "what lies beside is the leg's" >:: what_lies_beside_is_the_legs;
           "a wall that is not close is left out"
           >:: a_wall_that_is_not_close_is_left_out;
           "it gets out when held" >:: gets_out_when_held;
           "a landmark behind while backing out does not lead"
           >:: landmark_behind_while_backing_out_does_not_lead;
           "it runs back at once when held" >:: runs_back_at_once_when_held;
           "the sides swap on the way back" >:: sides_swap_on_the_way_back;
           "one turn at a time" >:: one_turn_at_a_time;
           "a turn not taken is given again" >:: a_turn_not_taken_is_given_again;
           "a turn from elsewhere is not waited for"
           >:: a_turn_from_elsewhere_is_not_waited_for;
           "it runs on as the sticks run out" >:: runs_on_as_the_sticks_run_out;
           "the next leg leads on" >:: the_next_leg_leads_on;
           "left is from where it was led" >:: left_is_from_where_it_was_led;
           "left after passed uses camera" >:: left_after_passed_uses_camera;
           "it begins to what was seen early" >:: begins_to_what_was_seen_early;
           "it goes on to what it lost once it shows"
           >:: goes_on_to_what_it_lost_once_it_shows;
           "it goes back to a leg it skipped" >:: goes_back_to_a_leg_it_skipped;
           "what was seen is of one leg" >:: what_was_seen_is_of_one_leg;
           "seen long ago does not count" >:: seen_long_ago_does_not_count;
           "it asks for the leg it is on" >:: asks_for_the_leg_it_is_on;
           "the same picture counts once" >:: the_same_picture_counts_once;
           "after the last leg it is at its end"
           >:: is_at_its_end_after_the_last_leg;
           "it gives up by the leg's name" >:: gives_up_by_the_legs_name;
           "each leg has its own two minutes"
           >:: each_leg_has_its_own_two_minutes;
           "it gives up with nothing read" >:: gives_up_with_nothing_read;
           "it gives up with pictures far apart"
           >:: gives_up_with_pictures_far_apart;
           "a battle is not counted" >:: a_battle_is_not_counted;
           "it runs at once after a flee" >:: runs_at_once_after_a_flee;
           "it goes back a leg, then two, then three"
           >:: goes_back_a_leg_then_two_then_three;
           "it runs the leg again from its heading"
           >:: runs_the_leg_again_from_its_heading;
           "a leg it could not go back from is not lost"
           >:: a_leg_it_could_not_go_back_from_is_not_lost;
           "it gives up after three times back"
           >:: gives_up_after_three_times_back;
         ])
