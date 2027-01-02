(* A plan's walk by a route's legs (Sv_walk_live.Live_leg_route), played through the
   live race on a scripted daemon ({!Scripted_meadow}), with made-up readers that
   find a tree and huts standing in its meadow. *)

open OUnit2
open Matchers
open Scripted_meadow
module Plane = Sv_overworld_sim.Sim_geometry
module Legs = Sv_rules.Route_legs
module Sight = Sv_walk_live.Landmark_sight

(* The meadow the readers look at. *)
let meadow : t option ref = ref None
let half_view = 37.

module Standing (Kind : sig
  val name : string
  val at : World.vec
  val radius : float
end) : Sv_walk_live.Landmark_reader.S = struct
  type t = { begun : bool; seen : Sight.t option }

  let read_by = Kind.name
  let none = { begun = false; seen = None }
  let begins t = { t with begun = true }

  (* None before a race has begun. *)
  let probes t ~picture =
    let any = List.hd (Sv_readers.Overworld.probes ~picture) in
    if t.begun then [ { any with id = Kind.name } ] else []

  (* Of a round one, from the camera's middle. *)
  let edges (m : Scripted_meadow.t) =
    let way = Plane.sub Kind.at m.world.player in
    let half =
      Plane.degrees (Float.asin (Float.min 1. (Kind.radius /. Plane.norm way)))
    in
    let middle =
      Sv_rules.Goal_route.wrap (Plane.heading_of way -. m.world.camera.heading)
    in
    (middle -. half, middle +. half)

  let look t ~camera (picture : Effects.measurements) =
    let left, right = edges (Option.get !meadow) in
    if not (List.mem_assoc Kind.name picture.probes) then t
    else if right < -.half_view || left > half_view then t
    else
      let seen =
        {
          Sight.left = camera +. Float.max left (-.half_view);
          right = camera +. Float.min right half_view;
          at_ms = picture.t_ms;
        }
      in
      { t with seen = Some seen }

  let last t = t.seen
end

let tree_at : World.vec = { x = 2.; y = 15. }
let huts_at : World.vec = { x = -15.; y = 24. }

let readers : (module Sv_walk_live.Landmark_reader.S) list =
  [
    (module Standing (struct
      let name = "tree"
      let at = tree_at
      let radius = 1.
    end));
    (module Standing (struct
      let name = "huts"
      let at = huts_at
      let radius = 2.
    end));
  ]

let leg ?(go = Legs.Ahead) name toward until : Legs.leg =
  {
    name;
    note = None;
    go;
    toward = Some toward;
    keep = None;
    slope = None;
    beside = { left = None; right = None };
    until;
  }

let landmark name : Legs.landmark = { name; looks = name; read_by = name }

let route landmarks legs =
  match Legs.make ~legs ~landmarks:(List.map landmark landmarks) with
  | Ok route -> route
  | Error why -> assert_failure why

let past_the_tree =
  leg "past the tree"
    (Legs.Pass { landmark = "tree"; on = Right })
    (Passed "tree")

let to_the_huts =
  leg "to the huts" ~go:(To_the Left) (Legs.To "huts") (Scene Dialog)

let routes_warning_of slope =
  let legs = [ { past_the_tree with slope }; to_the_huts ] in
  [ ("to-the-huts", route [ "tree"; "huts" ] legs) ]

let routes = routes_warning_of None

let walks ?(readers = readers) ?(routes = routes) ?(name = "to-the-huts") m =
  meadow := Some m;
  walks_by_legs (by_legs ~readers ~routes m) m name

(* Someone at the huts talks to whoever comes. *)
let talks_at_the_huts m =
  if World.distance m.world.player huts_at < 2. then m.talk <- true

let furthest_right_by_the_tree track =
  List.fold_left
    (fun most (p : World.vec) -> Float.max most p.x)
    neg_infinity
    (List.filter
       (fun (p : World.vec) -> Float.abs (p.y -. tree_at.y) < 1.)
       track)

let tracked ?tilt ?falls_deg ?others each_frame =
  let track = ref [] in
  let m =
    make ?tilt ?falls_deg ?others (fun m ->
        track := m.world.player :: !track;
        each_frame m)
  in
  (m, fun () -> !track)

let level = Sv_place.Walk_estimate.usual_tilt

let legs_told m =
  List.rev m.lines
  |> List.filter_map (fun line ->
         Scanf.sscanf_opt line "leg %d of 2, %s@," (fun n name -> (n, name)))
  |> List.sort_uniq compare

let test_to_the_huts _ =
  let m, track = tracked talks_at_the_huts in
  assert_that (walks m) is_ok;
  assert_that (let_go_ms m) is_empty;
  (* It aims at the crown's edge; the trunk is a second further right. *)
  assert_that (furthest_right_by_the_tree (track ())) (below 1.5);
  assert_that (legs_told m)
    (equal_to [ (1, "past the tree"); (2, "to the huts") ]);
  assert_that m.world.t_ms (below 45_000.)

(* What the log says of a race that began on the second leg. *)
let test_told_in_the_log _ =
  let m, _ = tracked talks_at_the_huts in
  assert_that (walks m) is_ok;
  let on_the_second =
    List.filter (String.starts_with ~prefix:"leg 2 of 2, to the huts") m.lines
  in
  assert_that (List.hd on_the_second)
    (all_of
       (List.map contains_substring
          [ "leads at -7"; "the camera at -7"; "on bare ground"; "huts -" ]))

let on_the_second = String.starts_with ~prefix:"leg 2 of 2"

(* One on each leg: begun again at its first, the walk would end on it. *)
let test_after_a_battle _ =
  let second = ref infinity in
  let m, _ =
    tracked (fun m ->
        if !second = infinity && List.exists on_the_second m.lines then
          second := m.world.t_ms;
        opens_a_battle ~at:6_000. m;
        opens_a_battle ~at:!second m;
        talks_at_the_huts m)
  in
  assert_that (walks m) is_ok;
  assert_that !second (below infinity)

(* One that stands a little right of the way straight ahead. *)
let in_the_way () = [ attacker ~from:{ x = 0.15; y = 5. } ~speed:0. () ]

(* Its first result comes late: asked for again with each change of sticks, it
   would hold up every one. *)
let test_the_movement_is_asked_for_once _ =
  let m, _ =
    tracked ~others:(in_the_way ()) (fun m ->
        opens_a_battle ~at:9_000. m;
        talks_at_the_huts m)
  in
  assert_that (walks m) is_ok;
  let is_shifts (p : Wire.probe_spec) = Option.is_some p.pixel_shifts in
  let asks = function
    | _, Wire.Subscribe specs -> List.exists is_shifts specs
    | _ -> false
  in
  assert_that (List.filter asks m.calls) (size_is 1);
  assert_that (List.filter is_shifts m.held) is_empty

(* The way is laid again before the player is past it. *)
let test_a_small_dodge_stays_small _ =
  let m, _ = tracked ~tilt:level ~others:(in_the_way ()) talks_at_the_huts in
  assert_that (walks m) is_ok;
  assert_that (dodges m) (elements_are [ equal_to (-15) ]);
  assert_that m.nearest (above 0.5)

(* On ground that falls as the lawn down to the river does. *)
let dodges_downhill slope =
  let m, _ =
    tracked ~tilt:level ~falls_deg:15. ~others:(in_the_way ())
      talks_at_the_huts
  in
  assert_that (walks ~routes:(routes_warning_of slope) m) is_ok;
  assert_that m.nearest (above 0.5);
  dodges m

let test_a_slope_warned_of_keeps_dodges_small _ =
  assert_that (dodges_downhill (Some Down)) (elements_are [ equal_to (-15) ]);
  (* Taken for level ground, it reads much too near. *)
  let sharpest = List.fold_left min 0 (dodges_downhill None) in
  assert_that sharpest (le (module Int_ord) (-30))

let test_a_talk_before_the_last_leg _ =
  let m, _ = tracked (fun m -> if m.world.t_ms >= 6_000. then m.talk <- true) in
  assert_that (walks m)
    (is_error_and_holds
       (all_of
          [
            contains_substring "talk_off_route";
            contains_substring "leg 1 of 2, past the tree";
          ]))

(* The camera begins level with a downhill slope's horizon mid-screen: only
   flat ground says that the true horizon is above it and raises it further. *)
let tilts_on_the_first_leg slope =
  let tilts = ref [] in
  let m, _ =
    tracked ~tilt:level (fun m ->
        if m.world.t_ms > 9_000. && m.world.t_ms < 11_000. then
          tilts := m.world.camera.tilt :: !tilts;
        talks_at_the_huts m)
  in
  assert_that (walks ~routes:(routes_warning_of slope) m) is_ok;
  !tilts

let test_a_slope_leaves_the_camera_down _ =
  let stays = float_equal ~epsilon:0.1 level in
  assert_that
    (tilts_on_the_first_leg (Some Down))
    (all_of [ not_ is_empty; each stays ]);
  assert_that
    (tilts_on_the_first_leg None)
    (all_of [ not_ is_empty; each (lt (module Float_ord) (level -. 5.)) ])

(* The checkpoint's other walks are read for nothing of its. *)
let test_nothing_once_over _ =
  let m, _ = tracked talks_at_the_huts in
  meadow := Some m;
  let by_legs = by_legs ~readers ~routes m in
  assert_that (walks_by_legs by_legs m "to-the-huts") is_ok;
  let listener = Sv_walk_live.Live_leg_route.listener by_legs in
  assert_that (listener.probes ()) is_empty

let runs_no_stick m =
  assert_that (List.filter (fun p -> snd p.left > 0.) m.played) is_empty

let test_refused _ =
  let m = make ignore in
  assert_that (walks ~name:"another" m)
    (is_error_and_holds (contains_substring "no_route"));
  assert_that
    (walks ~readers:[ List.hd readers ] m)
    (is_error_and_holds
       (all_of [ contains_substring "bad_route"; contains_substring "huts" ]));
  runs_no_stick m

let () =
  run_test_tt_main
    ("live_leg_route"
    >::: [
           "past the tree and left to the huts" >:: test_to_the_huts;
           "told in the log" >:: test_told_in_the_log;
           "on by the leg after a battle" >:: test_after_a_battle;
           "the movement is asked for once"
           >:: test_the_movement_is_asked_for_once;
           "a small dodge stays small" >:: test_a_small_dodge_stays_small;
           "a slope leaves the camera down"
           >:: test_a_slope_leaves_the_camera_down;
           "a slope warned of keeps dodges small"
           >:: test_a_slope_warned_of_keeps_dodges_small;
           "a talk before the last leg" >:: test_a_talk_before_the_last_leg;
           "no probes once over" >:: test_nothing_once_over;
           "routes refused before any stick" >:: test_refused;
         ])
