(* The walk from Station 2 to 3 by its legs, over the ground and the pictures of
   36 console walks ({!Walk_on_ground}). *)

open OUnit2
open Matchers
module World = Sv_overworld_sim.Sim_world
module Ground = Recorded_ground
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
           "dodges a Pokemon ahead" >:: test_dodges;
           "on after a battle" >:: on_after_a_battle 0.;
           "on after a battle that turned the camera right"
           >:: on_after_a_battle 30.;
           "or left" >:: on_after_a_battle (-30.);
           "falls" >:: test_falls;
         ])
