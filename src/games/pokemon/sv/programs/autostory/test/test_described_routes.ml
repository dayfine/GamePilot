(* Every described route checked in under ../routes, one folder per section,
   decodes and belongs to its folder; and the Station 2 to 3 route says what its
   file says. Nothing is faked: these are the program's own files. *)

open OUnit2
open Matchers
open Sv_rules.Described_route

let routes = "../routes"
let sections = List.sort compare (Array.to_list (Sys.readdir routes))

let decode section =
  let file name =
    Yojson.Safe.from_file (String.concat "/" [ routes; section; name ])
  in
  Sv_plan_format.Described_route_decode.section ~route:(file "route.json")
    ~landmarks:(file "landmarks.json")

let show_section = function
  | Ok name -> "section " ^ name
  | Error e -> "Error " ^ e

let decodes section _ =
  assert_that
    (Result.map (fun ((route : route), _) -> route.section) (decode section))
    (equal_to ~printer:show_section (Ok section))

let station_2_to_3 f _ =
  match decode "station-2-to-3" with
  | Ok (route, landmarks) -> f route landmarks
  | Error e -> failwith e

let headings =
  station_2_to_3 (fun route _ ->
      assert_that
        (List.map (fun l -> l.headings_deg) route.legs)
        (equal_to [ [ 70.; 95.; 55. ]; [ 30. ]; [ 20.; -35. ]; [ -35. ] ]))

let shown =
  station_2_to_3 (fun route _ ->
      assert_that
        (List.map (fun l -> l.shows) route.legs)
        (equal_to
           [
             Shows_grass (At_least 0.5);
             Shows_grass (At_most 0.2);
             Shows_grass (At_least 0.5);
             Shows_landmark "huts";
           ]))

let ends =
  station_2_to_3 (fun route _ ->
      assert_that
        (List.map (fun l -> l.until) route.legs)
        (equal_to
           [
             Until_grass (At_most 0.2);
             Until_grass (At_least 0.5);
             Until_heading (-35.);
             Until_sight "dialog";
           ]))

let described =
  station_2_to_3 (fun _ { landmarks; sights; _ } ->
      assert_that
        ( List.map (fun (l : landmark) -> l.name) landmarks,
          List.map (fun (s : sight) -> s.name) sights )
        (equal_to ([ "huts" ], [ "dialog" ])))

let suite =
  "described_routes"
  >::: List.map (fun s -> s ^ " decodes" >:: decodes s) sections
       @ [
           "station-2-to-3 headings" >:: headings;
           "station-2-to-3 shows" >:: shown;
           "station-2-to-3 ends" >:: ends;
           "station-2-to-3 landmarks and sights" >:: described;
         ]

let () = run_test_tt_main suite
