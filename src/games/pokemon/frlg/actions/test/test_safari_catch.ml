(* The Safari Zone's catch: the fork's turn tables (SafariOptimalAction) as
   the asset holds them, a battle's turns (auto_catch_safari: the table, then
   BALL), the menu corners, and a Safari plan's catch mode. *)

open Frlg_actions
module A = Safari_actions

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let names actions = String.concat " " (List.map A.name actions)

let table species balls_left () =
  match A.load () with
  | Error e -> "error: " ^ e
  | Ok t ->
      let actions = A.actions t ~species ~balls_left in
      Printf.sprintf "%d: %s" (List.length actions)
        (names (List.filteri (fun i _ -> i < 8) actions))

let turns () =
  let t = Safari_turns.start ~actions:A.[ Bait; Rock; Ball ] ~balls_left:3 in
  let chosen = List.init 5 (fun _ -> Safari_turns.next t) in
  Printf.sprintf "%s; %d balls left" (names chosen) (Safari_turns.balls_left t)

let corners () =
  A.[ Ball; Bait; Rock; Run ]
  |> List.map (fun a ->
         Safari_turns.presses a
         |> List.map Wire.string_of_button
         |> String.concat "")
  |> String.concat " / "

let plan ?(ball = "safari-ball") location =
  Printf.sprintf
    {|{"species": "chansey", "location": "%s", "tid": 1, "sid": 2,
       "frame_model": "switch", "ball": "%s", "balls": 30}|}
    location ball

let catch_mode json () =
  match Wild_rng_plan.decode (obj json) with
  | Error c -> Pokemon_engine.Failure.cause_to_string c
  | Ok { catch_mode = Throw_only; _ } -> "throw_only"
  | Ok { catch_mode = Catch_policy { policy; config }; _ } ->
      Printf.sprintf "%s, %d turns, status %b, safari %s" policy.ball_name
        policy.max_balls
        (Option.is_some policy.status_setter)
        (Option.value ~default:"none" config.safari_species)

let cases =
  [
    case "Chansey with 30 balls: BAIT twice, then mostly BALL"
      (table "chansey" 30) "43: BAIT BAIT BALL BALL BALL BAIT BALL BALL";
    case "Chansey with 1 ball: BAIT, ROCK, BALL" (table "chansey" 1)
      "3: BAIT ROCK BALL";
    case "Rhyhorn with 30 balls: BALL only" (table "rhyhorn" 30)
      "31: BALL BALL BALL BALL BALL BALL BALL BALL";
    case "an unknown species: no turns" (table "pikachu" 30) "0: ";
    case "no balls: no turns" (table "chansey" 0) "0: ";
    case "the table's turns, then BALL; a BALL uses a ball" turns
      "BAIT ROCK BALL BALL BALL; 0 balls left";
    case "BALL / BAIT / ROCK / RUN sit where FIGHT / BAG / POKéMON / RUN do"
      corners "LeftUpA / LeftUpRightA / RightUpLeftDownA / LeftUpRightDownA";
    case "a Safari plan catches with the Safari turns"
      (catch_mode (plan "safari_zone_area_2_north"))
      "safari-ball, 60 turns, status false, safari chansey";
    case "a Safari plan with another ball is an error"
      (catch_mode (plan ~ball:"luxury-ball" "safari_zone_entrance"))
      "bad_args: wild_rng: the Safari Zone throws safari-ball, not luxury-ball";
    case "a Safari Ball outside the Safari Zone is an error"
      (catch_mode (plan "route_10"))
      "bad_args: wild_rng: safari-ball is for the Safari Zone only";
  ]

let () = Table_test.run "safari_catch" cases
