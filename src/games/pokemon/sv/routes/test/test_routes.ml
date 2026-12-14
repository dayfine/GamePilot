(* SV's routes table: it loads, every route reads as a walk's route, and the
   plans that name a route walk exactly what they listed inline before
   (inline_routes.json keeps each converted walk's old args): the named route
   resolves to the old waypoint list, the walk decodes to the same args, and
   the route's effect (Route_effect: start, waypoints, end, length, headings)
   is the same. Then the errors: an unknown route, a plan's map that is not
   the route's, and a malformed table. *)

open OUnit2
open Matchers
module Table = Sv_routes.Route_table

let table = Result.get_ok (Table.load ())
let plans_dir = "../../programs/autostory/plans"
let where = "f: checkpoint.events[0].args."

let decode_walk args =
  match Sv_plan_format.action_of_plan ~game:"sv" "walk" with
  | None -> Error "walk is not an SV event kind"
  | Some read -> (
      match read ~where args with
      | Ok (Sv_rules.Action.Walk walk) -> Ok walk
      | Ok _ -> Error "not a walk"
      | Error e -> Error e)

let route_of (walk : Sv_rules.Walk_args.t) =
  match walk.path with
  | Route r -> Ok r
  | Legs _ | Sticks _ | Timed_sticks _ -> Error "not a route walk"

let effect_of args =
  Result.bind (decode_walk args) (fun w ->
      Result.map Route_effect.of_route (route_of w))

let every_route_reads _ =
  List.iter
    (fun (r : Table.route) ->
      assert_that
        (Result.map ignore
           (decode_walk [ ("by", `String "ride"); ("route", `String r.name) ]))
        (equal_to
           ~printer:(function Ok () -> r.name ^ " reads" | Error e -> e)
           (Ok ())))
    (Table.routes table)

(* The walk event [event] of plan file [plan]'s args. *)
let plan_args plan event =
  let json =
    Yojson.Safe.from_file (Filename.concat plans_dir (plan ^ ".plan.json"))
  in
  let open Yojson.Safe.Util in
  let events = json |> member "checkpoint" |> member "events" |> to_list in
  let e = List.find (fun e -> member "id" e = `String event) events in
  match member "args" e with `Assoc args -> args | _ -> failwith "args"

let split_key key =
  match String.split_on_char '#' key with
  | [ plan; event ] -> (plan, event)
  | _ -> failwith ("fixture key " ^ key)

let old_args = function `Assoc args -> args | _ -> failwith "old args"

(* The plan names its route, and that name's points are the old list. *)
let names_the_old_list ~plan ~event old _ =
  let args = plan_args plan event in
  match List.assoc_opt "route" args with
  | Some (`String name) ->
      assert_that
        (Result.map Table.waypoints_json (Table.find table name))
        (is_ok_and_holds
           (equal_to ~printer:Yojson.Safe.pretty_to_string
              (List.assoc "route" old)))
  | _ -> assert_failure (plan ^ "'s " ^ event ^ " does not name a route")

let decodes_as_before ~plan ~event old _ =
  assert_that
    (decode_walk (plan_args plan event))
    (is_ok_and_holds (equal_to (Result.get_ok (decode_walk old))))

let same_effect ~plan ~event old _ =
  assert_that
    (effect_of (plan_args plan event))
    (is_ok_and_holds
       (equal_to ~printer:Route_effect.to_string
          (Result.get_ok (effect_of old))))

let converted =
  match Yojson.Safe.from_file "inline_routes.json" with
  | `Assoc fixtures ->
      List.concat_map
        (fun (key, json) ->
          let plan, event = split_key key in
          let old = old_args json in
          [
            key ^ " names the old list" >:: names_the_old_list ~plan ~event old;
            key ^ " decodes as before" >:: decodes_as_before ~plan ~event old;
            key ^ " has the same effect" >:: same_effect ~plan ~event old;
          ])
        fixtures
  | _ -> failwith "inline_routes.json"

let refused args message _ =
  assert_that (decode_walk args)
    (is_error_and_holds (equal_to ~printer:Fun.id (where ^ message)))

let unknown_route =
  refused
    [ ("by", `String "ride"); ("route", `String "levincia_north_to_ridgee") ]
    "route: no route \"levincia_north_to_ridgee\"; did you mean \
     levincia_north_to_ridge?"

let another_map =
  refused
    [
      ("map", `String "levincia_south");
      ("by", `String "ride");
      ("route", `String "levincia_north_to_ridge");
    ]
    "map must be left out or \"east_province_three\", the map of route \
     \"levincia_north_to_ridge\"."

let parse_error text message _ =
  assert_that
    (Table.parse ~source:"t" ~fly_places:[ "a_pokecenter" ]
       (Yojson.Safe.from_string text))
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let table_of routes =
  {|{"format": "gamepilot-sv-routes/1", "game": "sv", "routes": {|} ^ routes
  ^ "}}"

let one_route ?(from = {|"a_pokecenter"|}) points =
  Printf.sprintf
    {|"r": {"map": "m", "from": %s, "to": [1, 2], "planner": "p", "points": [%s]}|}
    from points

let parse_errors =
  [
    "bad row"
    >:: parse_error
          (table_of (one_route {|["a", 1, 2]|}))
          "t: routes.r.points[0].must be [name, x, y, radius] (and an object \
           of fields).";
    "unknown fly place"
    >:: parse_error
          (table_of (one_route ~from:{|"b_pokecenter"|} {|["a", 1, 2, 3]|}))
          "t: routes.r.from: no fly place \"b_pokecenter\"; did you mean \
           a_pokecenter?";
    "no points"
    >:: parse_error
          (table_of (one_route ""))
          "t: routes.r.points must list one point or more.";
    "a route twice"
    >:: parse_error
          (table_of
             (one_route {|["a", 1, 2, 3]|} ^ ", " ^ one_route {|["a", 1, 2, 3]|}))
          "t: routes names r twice.";
  ]

let () =
  run_test_tt_main
    ("sv routes"
    >::: [
           "every route reads" >:: every_route_reads;
           "unknown route" >:: unknown_route;
           "another map" >:: another_map;
         ]
         @ converted @ parse_errors)
