(* A route's file and its ground's (Sv_plan_format.Goal_route_decode): small
   made-up ones decode, and each refusal is one thing changed of them. *)
open OUnit2
open Matchers
open Sv_rules.Goal_route
module Decode = Sv_plan_format.Goal_route_decode

let from = {|{"right": 1, "ahead": -2.5, "heading": 70}|}
let via = {|[{"right": 3, "ahead": 4}]|}
let goal = {|{"right": 3, "ahead": 9}|}

let described =
  {|{"legs": [{"leg": "on", "go": {"heading_deg": [0]},
     "until": {"heading_deg": 0}}], "landmarks": [], "sights": []}|}

let file ?(read_by = "maps") ?(ground = "lawn") ?(from = from) ?(via = via)
    ?(goal = goal) ?(more = "") () =
  Printf.sprintf
    {|{"read_by": "%s", "ground": "%s", "from": %s, "via": %s, "goal": %s,
       "unplaced_s": 25, "described": %s%s}|}
    read_by ground from via goal described more

let rocks = {|[{"id": "a", "kind": "rock", "points": [[6, 0], [7, 0.5]]}]|}
let lawn = Printf.sprintf {|{"maps": "1234", "hazards": %s}|}

let ground_of text =
  Decode.ground ~where:"lawn.json: " (Yojson.Safe.from_string text)

let decode ?(lawn = lawn rocks) text =
  let ground = function
    | "lawn" -> ground_of lawn
    | name -> Error (name ^ " is no ground")
  in
  Decode.route ~where:"walk.json: " ~ground (Yojson.Safe.from_string text)

let test_a_route_decodes _ =
  let rock =
    {
      id = "a";
      kind = Rock;
      points = [ { x = 6.; y = 0. }; { x = 7.; y = 0.5 } ];
    }
  in
  assert_that
    (decode (file ()))
    (is_ok_and_holds
       (all_of
          [
            field (fun r -> r.read_by) (equal_to (Maps { set = "1234" }));
            field
              (fun r -> r.from)
              (equal_to { x = 1.; y = -2.5; heading = 70. });
            field (fun r -> r.via) (equal_to [ { x = 3.; y = 4. } ]);
            field (fun r -> r.goal) (equal_to { x = 3.; y = 9. });
            field places (equal_to [ { x = 3.; y = 4. }; { x = 3.; y = 9. } ]);
            field (fun r -> r.floor) (equal_to Lawn);
            field (fun r -> r.hazards) (equal_to [ rock ]);
            field (fun r -> r.level_ground) (equal_to Nowhere);
            field (fun r -> r.unplaced_ms) (float_equal 25_000.);
            field (fun r -> List.length r.described.legs) (equal_to 1);
          ]))

let test_each_kind_of_hazard _ =
  let hazard kind =
    Printf.sprintf {|{"id": "a", "kind": "%s", "points": [[6, 0], [7, 1]]}|}
      kind
  in
  let kinds = List.map hazard [ "wall"; "rock"; "drop" ] in
  assert_that
    (ground_of (lawn (Printf.sprintf "[%s]" (String.concat ", " kinds))))
    (is_ok_and_holds
       (field
          (fun (g : Decode.ground) -> List.map (fun h -> h.kind) g.hazards)
          (equal_to [ Wall; Rock; Drop ])))

let test_file_names _ =
  let is_name name expected =
    assert_that (Decode.is_file_name name)
      (equal_to ~printer:(fun b -> Printf.sprintf "%S: %b" name b) expected)
  in
  List.iter (fun name -> is_name name true) [ "lawn"; "from-station-2"; "az09" ];
  List.iter
    (fun name -> is_name name false)
    [ ""; "Lawn"; "a_b"; "a.b"; "a/b"; ".."; "a b" ]

let marked = {|, "level_after": true|}
let level_via = Printf.sprintf {|[{"right": 3, "ahead": 4%s}]|} marked
let level_goal = Printf.sprintf {|{"right": 3, "ahead": 9%s}|} marked

let test_floor _ =
  let on name =
    decode
      ~lawn:
        (Printf.sprintf {|{"maps": "1", "floor": "%s", "hazards": []}|} name)
      (file ())
  in
  let is floor = is_ok_and_holds (field (fun r -> r.floor) (equal_to floor)) in
  assert_that (on "cave") (is Cave);
  assert_that (on "lawn") (is Lawn)

let test_level_ground _ =
  let reads text expected =
    assert_that (decode text)
      (is_ok_and_holds (field (fun r -> r.level_ground) (equal_to expected)))
  in
  reads (file ~via:level_via ()) (After 1);
  reads (file ~goal:level_goal ()) (After 2)

let refused ?lawn name text error =
  name >:: fun _ ->
  assert_that (decode ?lawn text) (is_error_and_holds (equal_to error))

let refusals =
  [
    refused "an unknown field"
      (file ~more:{|, "map": 2|} ())
      "walk.json: map is not a known field.";
    refused "another source of places"
      (file ~read_by:"minimap" ())
      "walk.json: read_by is \"maps\".";
    refused "a ground of another folder"
      (file ~ground:"../lawn" ())
      "walk.json: ground is a name of small letters, digits and \"-\".";
    refused "a ground that does not read" (file ~ground:"sand" ())
      "sand is no ground";
    refused "a start with no heading"
      (file ~from:{|{"right": 1, "ahead": 2}|} ())
      "walk.json: from.heading is missing.";
    refused "a place that is no number"
      (file ~via:{|[{"right": "3", "ahead": 4}]|} ())
      "walk.json: via[0].right is not a number.";
    refused "a place with no end"
      (file ~goal:{|{"right": 3, "ahead": 1e999}|} ())
      "walk.json: goal.ahead is not a number.";
    refused "an unknown field of the start"
      (file ~from:{|{"right": 1, "ahead": 2, "heading": 3, "x": 4}|} ())
      "walk.json: from.x is not a known field.";
    refused "an unknown field of a place"
      (file ~via:{|[{"right": 1, "ahead": 2, "x": 4}]|} ())
      "walk.json: via[0].x is not a known field.";
    refused "a level_after that is not true or false"
      (file ~goal:{|{"right": 3, "ahead": 9, "level_after": "yes"}|} ())
      "walk.json: goal.level_after is not true or false.";
    refused "a file of another shape" "[]"
      "walk.json: the file is not a JSON object.";
    refused "level ground from two places on"
      (file ~via:level_via ~goal:level_goal ())
      "walk.json: level_after is on one place at most.";
  ]

let without key =
  match Yojson.Safe.from_string (file ()) with
  | `Assoc fields ->
      Yojson.Safe.to_string (`Assoc (List.remove_assoc key fields))
  | _ -> assert_failure "the made-up route is an object"

let needs key =
  refused ("no " ^ key) (without key)
    (Printf.sprintf "walk.json: %s is missing." key)

let missing =
  List.map needs
    [ "read_by"; "ground"; "from"; "via"; "goal"; "unplaced_s"; "described" ]

let refused_ground name text error =
  refused ~lawn:text name (file ()) ("lawn.json: " ^ error)

let ground_refusals =
  [
    refused_ground "no maps named" {|{"hazards": []}|} "maps is missing.";
    refused_ground "no hazards named" {|{"maps": "1234"}|} "hazards is missing.";
    refused_ground "another floor"
      {|{"maps": "1234", "floor": "sand", "hazards": []}|}
      "floor is \"lawn\" or \"cave\".";
    refused_ground "an unknown field"
      {|{"maps": "1234", "hazards": [], "x": 1}|} "x is not a known field.";
    refused_ground "an unknown field of a hazard"
      (lawn
         {|[{"id": "a", "kind": "rock", "points": [[6, 0], [7, 0]], "x": 1}]|})
      "hazards[0].x is not a known field.";
    refused_ground "another kind"
      (lawn {|[{"id": "a", "kind": "tree", "points": [[6, 0]]}]|})
      "hazards[0].kind is \"rock\", \"drop\" or \"wall\".";
    refused_ground "a rock of one point"
      (lawn {|[{"id": "a", "kind": "rock", "points": [[6, 0]]}]|})
      "hazards[0].points are two at least.";
    refused_ground "a hazard with no id"
      (lawn {|[{"kind": "rock", "points": [[6, 0], [7, 0]]}]|})
      "hazards[0].id is missing.";
    refused_ground "a hazard of no kind"
      (lawn {|[{"id": "a", "points": [[6, 0], [7, 0]]}]|})
      "hazards[0].kind is missing.";
    refused_ground "a point of three numbers"
      (lawn {|[{"id": "a", "kind": "rock", "points": [[6, 0], [7, 0, 1]]}]|})
      "hazards[0].points[1] is not [right, ahead].";
    refused_ground "a point that is no list"
      (lawn {|[{"id": "a", "kind": "rock", "points": [6, 0]}]|})
      "hazards[0].points[0] is not [right, ahead].";
    refused_ground "a point's right that is no number"
      (lawn {|[{"id": "a", "kind": "rock", "points": [["6", 0], [7, 0]]}]|})
      "hazards[0].points[0][0] is not a number.";
    refused_ground "a point's ahead with no end"
      (lawn {|[{"id": "a", "kind": "rock", "points": [[6, 0], [7, 1e999]]}]|})
      "hazards[0].points[1][1] is not a number.";
    refused_ground "a file of another shape" "[]"
      "the file is not a JSON object.";
  ]

let () =
  run_test_tt_main
    ("goal_route_decode"
    >::: [
           "a route decodes" >:: test_a_route_decodes;
           "each kind of hazard" >:: test_each_kind_of_hazard;
           "names of files" >:: test_file_names;
           "floor" >:: test_floor;
           "level ground" >:: test_level_ground;
           "refusals" >::: refusals;
           "a field left out" >::: missing;
           "refusals of the ground" >::: ground_refusals;
         ])
