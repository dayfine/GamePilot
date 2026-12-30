(* Which walk a route's file picks (Sv_autostory_series.Route_walks): each of the
   two refuses, before any stick, what the other does not. *)
open OUnit2
open Matchers
module Walks = Sv_autostory_series.Route_walks
module Routes = Sv_autostory_series.Named_routes
module Legs = Sv_rules.Route_legs

let get = function Ok v -> v | Error e -> assert_failure e

let by_legs ~toward ~until landmarks =
  let leg : Legs.leg =
    {
      name = "on";
      note = None;
      go = Ahead;
      toward = Some (To toward);
      keep = None;
      slope = None;
      beside = { left = None; right = None };
      until;
    }
  in
  let landmark (name, read_by) : Legs.landmark =
    { name; looks = "round"; read_by }
  in
  Routes.By_legs
    (get (Legs.make ~legs:[ leg ] ~landmarks:(List.map landmark landmarks)))

let to_the_moon =
  by_legs ~toward:"moon" ~until:(Scene Dialog) [ ("moon", "moon_reader") ]

let to_the_huts =
  by_legs ~toward:"tree" ~until:(In_sight "huts")
    [ ("tree", "lone_tree"); ("huts", "station_huts") ]

let to_the_dip =
  by_legs ~toward:"dip" ~until:(In_sight "dip") [ ("dip", "bare_patch") ]

let by_places =
  Yojson.Safe.from_string
    {|{"read_by": "maps", "ground": "lawn", "from": {"right": 0, "ahead": 0,
       "heading": 0}, "via": [], "goal": {"right": 0, "ahead": 9},
     "unplaced_s": 8, "described": {"landmarks": [], "sights": [], "legs": [{"leg": "on",
     "go": {"heading_deg": [0]}, "until": {"ground": "grass"}}]}}|}
  |> Routes.decode ~where:"" ~ground:(fun _ ->
         Ok { Sv_plan_format.Goal_route_decode.set = "1234"; hazards = [] })
  |> get

let picture = { Wire.x = 0.; y = 0.; w = 1.; h = 1. }
let delays = Sv_motion.Loop_delays.on_console
let walks_of ?reader routes = Walks.make ~picture ~reader ~routes ~log:ignore

let refused route _ (reason : string) =
  let walks = walks_of [ ("legs", to_the_moon); ("places", by_places) ] in
  let played = ref false in
  let result =
    Walks.with_way walks ~delays ~route (fun _ ~estimate:_ _ ->
        played := true;
        Ok ())
  in
  assert_that result
    (is_error_and_holds
       (field
          (fun (c : Engine_run.Failure.cause) -> c.detail)
          (contains_substring reason)));
  assert_that !played (equal_to false)

let asks walks =
  List.map
    (fun (l : Sv_dodging.Frame_listener.t) -> l.probes () <> [])
    (Walks.listeners walks)

let a_map : Sv_walk_live.Point_map_files.t =
  let player : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. } in
  {
    id = "1234";
    focal = 0.65;
    maps =
      [
        {
          place = { name = "a"; stand = { player; tilt = 20. } };
          source = "made up";
          points = "a";
          descriptors = "a";
        };
      ];
  }

let hello =
  {|{"protocol":1,"daemon":"gamepilot-daemon/0.1","backend":{"kind":"switch","game_code":"","frame_rate":60,"width":1920,"height":1080,"viewport":{"x":0,"y":0,"w":1,"h":1},"game_size":{"width":1920,"height":1080}},"probe_kinds":[]}|}

(* A daemon that takes what it is asked, and shows no picture. *)
let obliging () : Session.transport =
  let due = Queue.create () in
  let answer : Wire.call -> Yojson.Safe.t = function
    | Hello _ -> Yojson.Safe.from_string hello
    | Upload_point_map { points; _ } ->
        Wire.json_of_upload_point_map_result points
    | Subscribe specs ->
        let ids = List.map (fun (p : Wire.probe_spec) -> `String p.id) specs in
        `Assoc [ ("subscribed", `List ids) ]
    | Unsubscribe ids ->
        let ids = List.map (fun id -> `String id) ids in
        `Assoc [ ("unsubscribed", `List ids) ]
    | _ -> `Assoc []
  in
  let send = function
    | Wire.Request { id; call } ->
        let response = Wire.Response { id; outcome = Ok (answer call) } in
        Queue.push (Session.Message response) due
    | _ -> ()
  in
  let wall_ms = ref 0. in
  let recv () =
    match Queue.take_opt due with
    | Some event -> event
    | None ->
        wall_ms := !wall_ms +. 1000.;
        Session.Idle
  in
  { send; recv; wall_ms = (fun () -> !wall_ms) }

(* With no maps, only the walk by legs has something to hear. *)
let test_by_legs_reads_the_way legs _ =
  let walks = walks_of [ ("legs", legs) ] in
  let on_the_walk = ref [] in
  let result =
    Session.run (obliging ()) @@ fun () ->
    Walks.with_way walks ~delays ~route:"legs" (fun _ ~estimate:_ _ ->
        on_the_walk := asks walks;
        Ok ())
  in
  assert_that result is_ok;
  assert_that (!on_the_walk, asks walks) (equal_to ([ true ], [ false ]))

(* With maps, the walk by places is led by them, and its legs are heard. *)
let test_by_places_with_maps _ =
  let on_the_walk = ref [] in
  let result =
    Session.run (obliging ()) @@ fun () ->
    Sv_walk_live.Place_reader.holding ~delays ~picture ~log:ignore (Some a_map)
    @@ fun reader ->
    let walks = walks_of ?reader [ ("places", by_places) ] in
    Walks.with_way walks ~delays ~route:"places" (fun _ ~estimate:_ _ ->
        on_the_walk := asks walks;
        Ok ())
  in
  assert_that result is_ok;
  assert_that !on_the_walk (equal_to [ true; false ])

let () =
  run_test_tt_main
    ("route walks"
    >::: [
           "by legs reads the way" >:: test_by_legs_reads_the_way to_the_huts;
           "by legs reads the dip" >:: test_by_legs_reads_the_way to_the_dip;
           "by places with maps" >:: test_by_places_with_maps;
           ("by its legs" >:: fun _ -> refused "legs" () "moon");
           ("by its places" >:: fun _ -> refused "places" () "maps");
           ("of no route" >:: fun _ -> refused "elsewhere" () "elsewhere");
         ])
