(* The walk from Station 2 to 3 by its legs, over the ground and the pictures of
   36 console walks ({!Walk_on_ground}). *)

open OUnit2
open Matchers
module World = Sv_overworld_sim.Sim_world
module Ground = Recorded_ground
module Shown = Sv_ways.Way_shown
module Ways = Sv_ground_shape.Ways_ahead
module Walk = Walk_on_ground

let ground = lazy (Ground.read "station_2_to_3_ground.json")

(* The route from this leg on, the first being 0. *)
let route ~from_leg =
  let only (key, value) =
    if key <> "legs" then (key, value)
    else
      let legs = Yojson.Safe.Util.to_list value in
      (key, `List (List.filteri (fun i _ -> i >= from_leg) legs))
  in
  let file = Yojson.Safe.from_file "station_2_to_3_legs.json" in
  let json = `Assoc (List.map only (Yojson.Safe.Util.to_assoc file)) in
  match Sv_plan_format.Route_legs_decode.route ~where:"legs" json with
  | Ok route -> route
  | Error why -> assert_failure why

let from_the_start : Walk.start =
  { at = { x = 2.; y = 1.6 }; heading = 90.; way_before = 0. }

(* The river is behind, the lone tree ahead: two legs are left. *)
let past_the_river : Walk.start =
  { at = { x = 40.; y = 17. }; heading = 40.; way_before = 40. }

let walks ?(from_leg = 0) ?turned_by_a_battle start wild =
  Walk.walk ?turned_by_a_battle (Lazy.force ground) (route ~from_leg)
    (Random.State.make [| 1 |])
    ~wild start

let ended = equal_to ~printer:Walk.ended_text

let test_to_the_huts _ =
  let w = walks ~from_leg:2 past_the_river [] in
  assert_that w.ended (ended At_the_huts);
  assert_that w.battles is_empty;
  assert_that w.dodges is_empty

(* How many ways to the left and to the right of the camera end so, in 20
   pictures seen from one place. *)
let ways_shown at ~camera found =
  let ground = Lazy.force ground in
  let rng = Random.State.make [| 1 |] in
  let ways _ =
    let look = Ground.look ground rng ~after:None at ~camera in
    let shown = Ground.shows look ~believed:camera ~at_ms:0. in
    Option.fold ~none:[] ~some:(fun near -> near.Shown.ways) shown.near
  in
  let so (way : Ways.way) = way.found = found && way.turn <> 0. in
  let left, right =
    List.concat (List.init 20 ways)
    |> List.filter so
    |> List.partition (fun (way : Ways.way) -> way.turn < 0.)
  in
  (List.length left, List.length right)

(* On the slope the edge is to the left; further on the rock is to the right. *)
let test_shows_what_is_close_by _ =
  let left, right = ways_shown { x = 10.; y = 2.5 } ~camera:100. Drop in
  assert_that left (gt (module Int_ord) right);
  let left, right = ways_shown { x = 25.; y = 2.5 } ~camera:60. Blocked in
  assert_that right (gt (module Int_ord) (2 * left))

(* The walks all ran right along the slope; none looked back there. *)
let test_nothing_in_sight_behind _ =
  let ground = Lazy.force ground in
  let shown camera =
    let rng = Random.State.make [| 1 |] in
    let look =
      Ground.look ground rng ~after:None { x = 10.; y = 2.5 } ~camera
    in
    Ground.shows look ~believed:camera ~at_ms:0.
  in
  let in_sight camera =
    let shown = shown camera in
    Option.is_some shown.walls.on_left
    || Option.is_some shown.walls.on_right
    || Option.is_some shown.riverbed
    || shown.sights <> []
  in
  let printer = string_of_bool in
  assert_that (in_sight 90.) (equal_to ~printer true);
  assert_that (in_sight (-90.)) (equal_to ~printer false);
  assert_that (shown (-90.)).camera (float_equal ~epsilon:0.01 (-90.))

let test_known_where_walks_ran _ =
  let known at = Ground.is_known (Lazy.force ground) at in
  let printer = string_of_bool in
  assert_that (known { x = 10.; y = 2.5 }) (equal_to ~printer true);
  assert_that (known { x = 10.; y = -30. }) (equal_to ~printer false)

(* A look a second, this much ground gained in each. *)
let gained_in seconds ~a_second =
  let place s =
    (Float.of_int s *. 1_000., { World.x = Float.of_int s *. a_second; y = 0. })
  in
  Walk.gained (List.rev (List.init (seconds + 1) place))

let test_gained _ =
  assert_that (gained_in 20 ~a_second:1.) is_none;
  assert_that (gained_in 40 ~a_second:0.) (is_some_and (float_equal 0.));
  assert_that (gained_in 40 ~a_second:1.) (is_some_and (float_equal 25.))

(* It stands on the way, 4 s ahead. *)
let test_dodges _ =
  let wild = [ World.thing "wild" Herd { x = 6.; y = 1.9 } ] in
  let w = walks from_the_start wild in
  assert_that (List.length w.dodges) (gt (module Int_ord) 0)

(* It is upon the player before a dodge can help. The legs' headings hold for a
   camera that the battle turned, though the walk is not told of the turn. *)
let on_after_a_battle turned _ =
  let motion = World.Ambush { at_ms = 5_000. } in
  let wild = [ World.thing ~motion "wild" Herd { x = 90.; y = 90. } ] in
  let turned_by_a_battle () = turned in
  let w = walks ~from_leg:2 ~turned_by_a_battle past_the_river wild in
  assert_that w.battles (size_is 1);
  assert_that w.ended (ended At_the_huts)

(* The camera goes on turning for a moment after the Pokémon is met, which the
   walk does not see either. *)
let test_met_while_turning _ =
  let motion = World.Ambush { at_ms = 300. } in
  let wild = [ World.thing ~motion "wild" Herd { x = 90.; y = 90. } ] in
  let start = { past_the_river with heading = 110. } in
  let w = walks ~from_leg:2 ~turned_by_a_battle:(fun () -> 0.) start wild in
  assert_that w.battles (size_is 1);
  assert_that w.ended (ended At_the_huts)

(* Off the slope's left side, looking over it. *)
let test_falls _ =
  let start : Walk.start =
    { at = { x = 16.; y = 3. }; heading = 0.; way_before = 0. }
  in
  assert_that (walks start []).ended (ended Fell)

let () =
  run_test_tt_main
    ("walk on recorded ground"
    >::: [
           "to the huts" >:: test_to_the_huts;
           "shows what is close by" >:: test_shows_what_is_close_by;
           "nothing is in sight where no walk looked"
           >:: test_nothing_in_sight_behind;
           "known where walks ran" >:: test_known_where_walks_ran;
           "how far he really came" >:: test_gained;
           "dodges a Pokemon ahead" >:: test_dodges;
           "on after a battle" >:: on_after_a_battle 0.;
           "on after a battle that turned the camera right"
           >:: on_after_a_battle 30.;
           "or left" >:: on_after_a_battle (-30.);
           "on after a battle met while turning" >:: test_met_while_turning;
           "falls" >:: test_falls;
         ])
