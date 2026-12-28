(* Every route under ../routes decodes with the ground it names under
   ../grounds, and the legs say what their files say. Nothing is
   faked: these are the program's own files. *)

open OUnit2
open Matchers
open Sv_rules.Described_route
module Goal_route = Sv_rules.Goal_route
module Decode = Sv_plan_format.Goal_route_decode

let json folder name =
  Yojson.Safe.from_file (Printf.sprintf "../%s/%s.json" folder name)

let ground name = Decode.ground ~where:(name ^ ": ") (json "grounds" name)
let route name = Decode.route ~where:(name ^ ": ") ~ground (json "routes" name)

let names =
  Sys.readdir "../routes" |> Array.to_list
  |> List.map Filename.remove_extension
  |> List.sort compare

let decodes name _ =
  assert_that
    (Result.map (fun _ -> name) (route name))
    (is_ok_and_holds (equal_to name))

let of_station_2_to_3 f _ =
  match route "station-2-to-3" with
  | Ok route -> f route
  | Error e -> assert_failure e

let station_2_to_3 f =
  of_station_2_to_3 (fun (route : Goal_route.t) -> f route.described)

let places =
  of_station_2_to_3 (fun route ->
      assert_that route
        (all_of
           [
             field
               (fun (r : Goal_route.t) -> r.from)
               (equal_to ({ x = 0.; y = 0.; heading = 0. } : Goal_route.pose));
             field (fun r -> List.length (Goal_route.places r)) (equal_to 13);
             field
               (fun (r : Goal_route.t) -> r.goal)
               (equal_to ({ x = 29.2; y = 50.1 } : Goal_route.point));
             field
               (fun (r : Goal_route.t) -> r.level_ground)
               (equal_to (Goal_route.After 8));
             field
               (fun (r : Goal_route.t) -> List.length r.hazards)
               (equal_to 30);
           ]))

let headings =
  station_2_to_3 (fun route ->
      assert_that
        (List.map (fun l -> l.headings_deg) route.legs)
        (equal_to [ [ 70.; 95.; 55. ]; [ 30. ]; [ 20.; -35. ]; [ -35. ] ]))

(* What each leg says of its ground: the side to keep, the slope, the edges
   and the landmarks that confirm it. *)
let grounds =
  [
    ( "station-2-to-3",
      [
        (None, Some Down, [ Left ], []);
        (None, None, [], []);
        (None, None, [], []);
        (None, None, [], [ "huts" ]);
      ] );
    ( "station-1-to-2",
      [
        (Some Left, None, [ Left ], [ "tree with the beam" ]);
        (None, Some Down, [ Left ], []);
        (None, None, [ Left; Right ], [ "huts" ]);
      ] );
    ( "entrance-to-station-1",
      [
        (None, None, [ Right ], []);
        (None, Some Down, [ Right ], []);
        (None, None, [], []);
        (None, None, [ Right ], []);
        (None, None, [ Right ], []);
        (None, Some Down, [ Right ], [ "huts" ]);
      ] );
    ( "station-3-to-cavern",
      [
        (None, None, [], [ "cave mouth" ]);
        (None, None, [], []);
        (None, None, [], []);
      ] );
  ]

let leg_grounds (name, expected) =
  name ^ " grounds of the legs" >:: fun _ ->
  assert_that
    (Result.map
       (fun (r : Goal_route.t) ->
         List.map
           (fun l -> (l.keep, l.slope, l.drop, l.confirm))
           r.described.legs)
       (route name))
    (is_ok_and_holds (equal_to expected))

let ends =
  station_2_to_3 (fun route ->
      assert_that
        (List.map (fun l -> l.until) route.legs)
        (equal_to
           [
             Until_ground Bare;
             Until_ground Grass;
             Until_heading (-35.);
             Until_sight "dialog";
           ]))

let described =
  station_2_to_3 (fun { landmarks; sights; _ } ->
      assert_that
        ( List.map (fun (l : cue) -> l.name) landmarks,
          List.map (fun (s : cue) -> s.name) sights )
        (equal_to ([ "huts" ], [ "dialog" ])))

let suite =
  "described_routes"
  >::: List.map (fun name -> name ^ " decodes" >:: decodes name) names
       @ [
           "station-2-to-3 places" >:: places;
           "station-2-to-3 headings" >:: headings;
           "station-2-to-3 ends" >:: ends;
           "station-2-to-3 landmarks and sights" >:: described;
         ]
       @ List.map leg_grounds grounds

let () = run_test_tt_main suite
