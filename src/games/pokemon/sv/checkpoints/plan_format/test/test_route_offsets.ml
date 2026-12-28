(* A walk's route written as its shape, a start and offsets
   (Route_offsets_decode): the points it reads, a point's own radius, and the
   errors. Then each plan shortened by dev/maps/sv_route_legs.py against its
   planner route before (planner_routes.json keeps each walk's old args): the
   walk is the same but for its pins, which are some of the old pins in the
   old order with their old radii, from the same first to the same last, and
   the two paths lie within 2 px of each other (Route_effect). *)

open OUnit2
open Matchers
module Walk = Sv_rules.Walk_args

let where = "f: checkpoint.events[0].args."
let plans_dir = "../../../programs/autostory/plans"
let tolerance = 2.

let decode_walk args =
  match Sv_plan_format.action_of_plan ~game:"sv" "walk" with
  | None -> Error "walk is not an SV event kind"
  | Some read -> (
      match read ~where args with
      | Ok (Sv_rules.Action.Move (Walk walk)) -> Ok walk
      | Ok _ -> Error "not a walk"
      | Error e -> Error e)

let route_of (walk : Walk.t) =
  match walk.path with
  | Route r -> r
  | Legs _ | Sticks _ | Timed_sticks _ | Named_route _ ->
      failwith "not a route walk"

let walk_of_json text =
  match Yojson.Safe.from_string text with
  | `Assoc args -> decode_walk args
  | _ -> Error "args are not an object"

let pins text =
  Result.map
    (fun w ->
      List.map
        (fun (p : Walk.waypoint) -> (p.name, p.pin.x, p.pin.y, p.stop_radius))
        (route_of w).waypoints)
    (walk_of_json text)

let pins_are text want _ =
  assert_that (pins text)
    (is_ok_and_holds
       (equal_to
          ~printer:(fun ps ->
            String.concat "; "
              (List.map
                 (fun (n, x, y, r) -> Printf.sprintf "%s (%g, %g) %g" n x y r)
                 ps))
          want))

let refused text message _ =
  assert_that
    (Result.map ignore (walk_of_json text))
    (equal_to
       ~printer:(function Ok () -> "Ok" | Error e -> e)
       (Error (where ^ message)))

let ride route = {|{"map": "m", "by": "ride", "route": |} ^ route ^ "}"

let decoder_cases =
  [
    "a start and offsets"
    >:: pins_are
          (ride
             {|{"name": "road", "radius": 8, "from": [10, 20], "offsets": [[5, -3], [0, -10]]}|})
          [
            ("road_01", 10., 20., 8.);
            ("road_02", 15., 17., 8.);
            ("road_03", 15., 7., 8.);
          ];
    "a point's own radius"
    >:: pins_are
          (ride
             {|{"name": "r", "radius": 8, "from": [0, 0, 6], "offsets": [[3, 4, 2.5]]}|})
          [ ("r_01", 0., 0., 6.); ("r_02", 3., 4., 2.5) ];
    "a bad offset"
    >:: refused
          (ride {|{"name": "r", "radius": 8, "from": [0, 0], "offsets": [[1]]}|})
          "route.offsets[0] must be [dx, dy] or [dx, dy, radius].";
    "an unknown field"
    >:: refused
          (ride
             {|{"name": "r", "radius": 8, "from": [0, 0], "offsets": [], "step": 2}|})
          "route.step is not a known field.";
  ]

(* The walk event [event] of plan file [plan]'s args. *)
let plan_args plan event =
  let json =
    Yojson.Safe.from_file (Filename.concat plans_dir (plan ^ ".plan.json"))
  in
  let open Yojson.Safe.Util in
  let events = json |> member "checkpoint" |> member "events" |> to_list in
  let e = List.find (fun e -> member "id" e = `String event) events in
  match member "args" e with `Assoc args -> args | _ -> failwith "args"

let decoded args = Result.get_ok (decode_walk args)

(* The walk but its route's pins. *)
let same_but_pins ~before ~after _ =
  let strip (w : Walk.t) =
    { w with path = Route { (route_of w) with waypoints = [] } }
  in
  assert_that (strip (decoded after)) (equal_to (strip (decoded before)))

(* Each kept pin is an old one, with its radius, in the old order. *)
let kept_pins ~before ~after _ =
  let pin (w : Walk.waypoint) = (w.pin.x, w.pin.y, w.stop_radius) in
  let old = List.map pin (route_of (decoded before)).waypoints in
  let rec subsequence kept old =
    match (kept, old) with
    | [], _ -> true
    | _, [] -> false
    | k :: ks, o :: os ->
        if k = o then subsequence ks os else subsequence kept os
  in
  assert_bool "the kept pins are old pins in order"
    (subsequence (List.map pin (route_of (decoded after)).waypoints) old)

let same_effect ~before ~after _ =
  let effect_of args = Route_effect.of_route (route_of (decoded args)) in
  let old = effect_of before and now = effect_of after in
  assert_bool
    (Printf.sprintf "%s within %g px of %s (%.2f px apart)"
       (Route_effect.to_string now)
       tolerance
       (Route_effect.to_string old)
       (Route_effect.deviation old now))
    (Route_effect.same_within ~tolerance old now)

let shortened =
  match Yojson.Safe.from_file "planner_routes.json" with
  | `Assoc fixtures ->
      List.concat_map
        (fun (key, json) ->
          let plan, event =
            match String.split_on_char '#' key with
            | [ p; e ] -> (p, e)
            | _ -> failwith key
          in
          let before =
            match json with `Assoc a -> a | _ -> failwith "old args"
          in
          let after = plan_args plan event in
          [
            key ^ " the same walk" >:: same_but_pins ~before ~after;
            key ^ " keeps old pins" >:: kept_pins ~before ~after;
            key ^ " the same effect" >:: same_effect ~before ~after;
          ])
        fixtures
  | _ -> failwith "planner_routes.json"

let () = run_test_tt_main ("route offsets" >::: decoder_cases @ shortened)
