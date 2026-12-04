(* The [walk_route] plan step: its decoding, and a scripted walk of the
   Wedgehurst map's [route1_bridge -> lab_door] through [Story_checkpoint]. *)

open OUnit2
open Matchers
module Walk = Swsh_actions.Screen_walk
module Story = Swsh_autostory.Story_checkpoint
module Waypoint_map = Pokemon_waypoint.Waypoint_map
module Route_compiler = Pokemon_waypoint.Route_compiler

let plan =
  match Swsh_engine.Plan_decode.load "walk_route.plan.json" with
  | Ok plan -> plan
  | Error reason -> failwith reason

let wedgehurst () =
  Pokemon_waypoint.Decode.of_file "../../../maps/wedgehurst.json"

let decode fields =
  match Swsh_plan_format.action_of_plan ~game:"swsh" "walk_route" with
  | None -> Error "no walk_route decoder"
  | Some decode -> decode ~where:"args." fields

let route_args =
  [
    ("map", `String "wedgehurst");
    ("from", `String "route1_bridge");
    ("to", `String "lab_door");
  ]

let has_prefix prefix =
  matching ~msg:("starts with " ^ prefix)
    (function
      | Error reason when String.starts_with ~prefix reason -> Some true
      | _ -> None)
    (equal_to true)

let test_decodes_route _ =
  assert_that
    (decode (("end", `String "dialog") :: route_args))
    (equal_to
       (Ok
          (Swsh_rules.Action.Walk_route
             {
               map = "wedgehurst";
               from_node = "route1_bridge";
               to_node = "lab_door";
               route_style = Steer;
               last_stop = Some Dialog;
             })))

let test_keeps_map_stop_without_end _ =
  match decode route_args with
  | Ok (Swsh_rules.Action.Walk_route { last_stop; _ }) ->
      assert_that last_stop (equal_to None)
  | _ -> assert_failure "walk_route not decoded"

let test_rejects_bad_args _ =
  assert_that
    (decode (("end", `String "fade_black") :: route_args))
    (has_prefix "args.end must be");
  assert_that (decode (List.tl route_args |> List.tl)) (has_prefix "args.");
  assert_that (decode (("legs", `List []) :: route_args)) (has_prefix "args.");
  assert_that
    (decode
       [
         ("map", `String "wedgehurst");
         ("from", `String "");
         ("to", `String "lab_door");
       ])
    (has_prefix "args.from must name a map node")

type fake = {
  inputs : Wire.command list ref;
  logs : string list ref;
  steps : Story.game_steps;
}

let fake_game_steps ~load_map screens =
  let inputs = ref [] and logs = ref [] and remaining = ref screens in
  let at_ms = ref 0. in
  let read_screen () =
    at_ms := !at_ms +. 25.;
    match !remaining with
    | observation :: rest ->
        remaining := rest;
        Walk.{ at_ms = !at_ms; observation }
    | [] -> Walk.{ at_ms = !at_ms; observation = Unknown }
  in
  let walk : Walk.game_steps =
    {
      submit = (fun cmd -> inputs := cmd :: !inputs);
      race =
        (fun cmd ~stop:_ ->
          inputs := cmd :: !inputs;
          Finished);
      confirm_control = (fun () -> Ok ());
      read_screen;
      log = (fun line -> logs := line :: !logs);
    }
  in
  let unsupported _ =
    Error (Engine_run.Failure.cause ~repeats:true "unsupported" "story action")
  in
  let steps : Story.game_steps =
    {
      walk;
      mash_until_overworld = (fun ~flee:_ ~b_after_a:_ -> unsupported ());
      open_menu = unsupported;
      load_map;
      game_actions = [];
      read_position = (fun () -> None);
      run_builtin = unsupported;
      save = unsupported;
      log = (fun line -> logs := line :: !logs);
    }
  in
  { inputs; logs; steps }

let run fake =
  Story.run fake.steps plan |> Result.map_error Story.failure_to_string

let first_leg () =
  match wedgehurst () with
  | Error reason -> assert_failure reason
  | Ok map -> (
      match
        Route_compiler.compile map ~from_node:"route1_bridge"
          ~to_node:"lab_door"
      with
      | Ok (leg :: _) -> leg
      | _ -> assert_failure "route1_bridge -> lab_door did not compile")

let test_walks_compiled_route _ =
  (* The timed plaza leg ends on the overworld; the Lab leg, its stop replaced
     by [dialog], slices until Leon's cutscene opens. *)
  let fake =
    fake_game_steps
      ~load_map:(fun _ -> wedgehurst ())
      [ Overworld; Endpoint Dialog ]
  in
  assert_that (run fake) (equal_to (Ok ()));
  let leg = first_leg () in
  let expected =
    Switch.Stick_tilt.tilt ~degrees:leg.heading_deg ~duration_ms:leg.duration_ms
      ~release_ms:0 ()
  in
  assert_that (Ok (List.hd (List.rev !(fake.inputs)))) (equal_to expected);
  assert_that
    (List.exists
       (fun line ->
         Strings.Contains.substring line "main_street_south -> lab_door"
         && Strings.Contains.substring line "until dialog")
       !(fake.logs))
    (equal_to true)

let test_fails_without_map _ =
  let fake =
    fake_game_steps ~load_map:(fun _ -> Error "no wedgehurst.json") []
  in
  assert_that (run fake) (has_prefix "walk_to_lab: ");
  assert_that !(fake.inputs) (equal_to [])

let grass_map =
  Pokemon_waypoint.Decode.of_string
    {|{"format": "gamepilot-waypoint-map/1", "game": "swsh", "area": "wedgehurst",
       "units_per_sec": 50.0,
       "nodes": {"route1_bridge": {"pos": [0, 100], "kind": "door"},
                 "lab_door": {"pos": [0, 0], "kind": "door"}},
       "edges": [{"from": "route1_bridge", "to": "lab_door", "grass": true}]}|}

let test_refuses_grass_legs _ =
  let fake = fake_game_steps ~load_map:(fun _ -> grass_map) [] in
  match run fake with
  | Error reason ->
      assert_that
        (Strings.Contains.substring reason "does not clear wild battles")
        (equal_to true);
      assert_that !(fake.inputs) (equal_to [])
  | Ok () -> assert_failure "grass route unexpectedly walked"

let plan_routes file =
  match Swsh_engine.Plan_decode.load file with
  | Error reason -> assert_failure reason
  | Ok (plan : Swsh_engine.Plan.t) ->
      List.filter_map
        (fun (event : Swsh_engine.Plan.event) ->
          match event.kind with
          | Game (Walk_route route) -> Some route
          | _ -> None)
        plan.checkpoint.events

let test_route1_to_lab_compiles _ =
  (* 01.10's mapped route starts where its corner anchor localizes. *)
  match
    (plan_routes "../plans/01.10-route1-to-lab.plan.json", wedgehurst ())
  with
  | [ route ], Ok map ->
      assert_that route.from_node (equal_to "route1_west_corner");
      assert_that
        (Result.map List.length
           (Route_compiler.compile map ~from_node:route.from_node
              ~to_node:route.to_node))
        (equal_to (Ok 4))
  | _, Error reason -> assert_failure reason
  | _ -> assert_failure "01.10 should have one walk_route"

let suite =
  "walk_route"
  >::: [
         "decodes a route" >:: test_decodes_route;
         "keeps the map's stop without end" >:: test_keeps_map_stop_without_end;
         "rejects bad args" >:: test_rejects_bad_args;
         "walks the compiled route" >:: test_walks_compiled_route;
         "fails without its map" >:: test_fails_without_map;
         "refuses grass legs" >:: test_refuses_grass_legs;
         "01.10's route compiles" >:: test_route1_to_lab_compiles;
       ]

let () = run_test_tt_main suite
