(* Where the program's described legs end (Sv_ways.Leg_progress) on recorded
   console walks. leg_walks.json holds, picture by picture, how long each walk
   had run (given to the follower as the time), where it ran, what the ground
   ahead was (b bare, g grass, - unclear) and the place its maps gave, which
   only the expected ends below use. The follower's 1.5 s was chosen on these
   same walks. *)

open OUnit2
open Matchers
module Progress = Sv_ways.Leg_progress
module Described = Sv_rules.Described_route
module Decode = Sv_plan_format.Goal_route_decode
module Json = Yojson.Safe.Util

let ground name =
  Decode.ground ~where:name
    (Yojson.Safe.from_file (Printf.sprintf "../grounds/%s.json" name))

let legs name =
  match
    Decode.route ~where:name ~ground
      (Yojson.Safe.from_file (Printf.sprintf "../routes/%s.json" name))
  with
  | Ok route -> route.described.legs
  | Error e -> assert_failure e

let numbers key walk =
  Json.(member key walk |> to_list |> List.map to_number) |> Array.of_list

let ground_of = function
  | 'b' -> Some Described.Bare
  | 'g' -> Some Described.Grass
  | _ -> None

let looks walk =
  let ran = numbers "ran_ms" walk and heading = numbers "heading" walk in
  let ground = Json.(member "ground" walk |> to_string) in
  List.init (Array.length ran) (fun i : Progress.look ->
      {
        at_ms = ran.(i);
        heading = heading.(i);
        ground = ground_of ground.[i];
        shows = [];
      })

(* The place, right and ahead, at which each leg ends. *)
let ends walk =
  let right = numbers "right" walk and ahead = numbers "ahead" walk in
  let step (t, i, ends) look =
    let next = Progress.look t look in
    let ended = Progress.leg next <> Progress.leg t in
    (next, i + 1, if ended then (right.(i), ahead.(i)) :: ends else ends)
  in
  let start = Progress.start (legs Json.(member "route" walk |> to_string)) in
  let _, _, ends = List.fold_left step (start, 0, []) (looks walk) in
  List.rev ends

(* Each walk by its recording, with its ends. *)
let expected =
  [
    ( "2026-12-28-99.92-entrance-to-station-1-maps-testing-5",
      [
        (-7.4, 17.8); (-16.9, 24.8); (-26.2, 33.9); (-30.0, 50.3); (-41.9, 60.1);
      ] );
    ( "2026-12-28-99.92-entrance-to-station-1-maps-testing-6",
      [
        (-7.1, 16.5); (-13.9, 22.9); (-25.5, 34.3); (-27.5, 45.9); (-41.5, 61.9);
      ] );
    ( "2026-12-28-99.97-area-zero-station-1-to-2-testing-2",
      [ (-45.0, 12.9); (-58.8, 6.7) ] );
    ( "2026-12-28-99.97-area-zero-station-1-to-2-testing-3",
      [ (-44.2, 13.3); (-60.6, 7.6) ] );
    ( "2026-12-27-99.98-area-zero-station-2-to-3-testing-11",
      [ (34.9, 9.4); (42.0, 18.9); (43.1, 27.7) ] );
    ( "2026-12-27-99.98-area-zero-station-2-to-3-testing-13",
      [ (35.1, 9.5); (39.8, 16.3); (42.8, 27.1) ] );
  ]

let walks = lazy (Json.to_list (Yojson.Safe.from_file "leg_walks.json"))
let run walk = Json.(member "run" walk |> to_string)

let test_walk (name, expected) =
  name >:: fun _ ->
  let walk = List.find (fun walk -> run walk = name) (Lazy.force walks) in
  let place (right, ahead) = Printf.sprintf "(%.1f, %.1f)" right ahead in
  assert_that (ends walk)
    (elements_are (List.map (equal_to ~printer:place) expected))

let test_every_walk _ =
  assert_that
    (List.map run (Lazy.force walks))
    (elements_are
       (List.map (fun (name, _) -> equal_to ~printer:Fun.id name) expected))

let () =
  run_test_tt_main
    ("legs_on_recorded_walks"
    >::: [
           "every walk is tested" >:: test_every_walk;
           "where the legs end" >::: List.map test_walk expected;
         ])
