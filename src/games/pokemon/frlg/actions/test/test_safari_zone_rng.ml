(* The Safari Zone's Wild RNG targets: the fork's gate and walk presses
   (PokemonFRLG_BlindNavigation.cpp) add up to its walk durations (but West's,
   whose constant counts 200 ms more than its presses: both kept), a "grass"
   plan at a Safari Zone location decodes to its area, and its target is timed
   past the route with Sweet Scent's last Down waiting for the rest. A miss is
   caught by the table of the species it shows. *)

open Frlg_actions
module Route = Frlg_rng.Safari_zone_route
module T = Frlg_rng.Rng_timings

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let durations () =
  let walk a =
    Printf.sprintf "%s %d=%d" (Route.name a)
      (Safari_zone_presses.duration_ms (Safari_zone_presses.walk a))
      (Route.walk_ms a)
  in
  Printf.sprintf "entrance %d=%d; %s"
    (Safari_zone_presses.duration_ms Safari_zone_presses.entrance)
    Route.entrance_ms
    (String.concat "; " (List.map walk Route.all))

let plan ?(method_ = "grass") location =
  let ball =
    if String.starts_with ~prefix:"safari" location then "safari-ball"
    else "poke-ball"
  in
  Printf.sprintf
    {|{"species": "chansey", "location": "%s", "method": "%s",
       "tid": 12345, "sid": 54321, "frame_model": "switch",
       "advances": [1000, 60000], "ball": "%s", "balls": 30}|}
    location method_ ball

let decode json () =
  match Wild_rng_plan.decode (obj json) with
  | Ok t ->
      Printf.sprintf "%s, route %s ms"
        (Wild_rng_plan.encounter_method_to_string t.encounter_method)
        (Option.fold ~none:"none" ~some:string_of_int
           (Wild_encounter_method.safari_route_ms t.encounter_method))
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let timed ~route_ms ingame_delay_ms =
  let advances =
    int_of_float
      (float_of_int ingame_delay_ms *. 2.0 /. T.switch.frame_duration_ms)
    + T.continue_screen_frames + 352
  in
  match
    T.safari_sweet_scent ~route_ms T.switch ~seed_delay_ms:40000 ~advances
      ~use_teachy_tv:false T.no_calibrations
  with
  | Ok t -> Printf.sprintf "ok, in-game %d" t.ingame_delay_ms
  | Error e -> "error: " ^ e

let last_wait = function
  | Wire.Press { buttons = [ Wire.Down ]; cooldown_ms; _ } -> Some cooldown_ms
  | _ -> None

(* The North target for a shiny Chansey on the Switch seed table: the wait
   before Sweet Scent's last A is what the route and the presses leave. *)
let north_target () =
  let t =
    Result.get_ok (Wild_rng_plan.decode (obj (plan "safari_zone_area_2_north")))
  in
  match Wild_rng_plan.target t with
  | Error e -> "error: " ^ e
  | Ok tgt ->
      let presses =
        Wild_rng_steps.blind_presses_for t.encounter_method tgt.timings
      in
      let wait = List.filter_map last_wait presses |> List.rev |> List.hd in
      Printf.sprintf "%s; wait %b; %d presses" tgt.encounter.species
        (wait
        = tgt.timings.ingame_delay_ms - Route.route_ms North
          - T.safari_sweet_scent_fixed_duration_ms)
        (List.length presses)

(* The table a visual miss is caught by: the species the battle's opening
   reads (testing-3: an Exeggcute met by Chansey's table), the plan's when
   unread, none off the Safari Zone. *)
let miss_table ?(location = "safari_zone_area_2_north") foe () =
  let t = Result.get_ok (Wild_rng_plan.decode (obj (plan location))) in
  let config =
    Rng_calibrated_steps.miss_config ~foe_species:(fun () -> foe) t.catch_mode
  in
  Option.value config.safari_species ~default:"none"

let cases =
  [
    case "a Safari miss is caught by the read foe's table"
      (miss_table (Some "exeggcute"))
      "exeggcute";
    case "a Safari miss whose species did not read: the plan's table"
      (miss_table None) "chansey";
    case "a miss off the Safari Zone has no table"
      (miss_table ~location:"route_10" (Some "exeggcute"))
      "none";
    case "the fork's presses add up to its durations, West's 200 ms short"
      durations
      "entrance 20000=20000; center 2170=2170; east 17660=17660; north \
       18910=18910; west 32730=32930";
    case "grass at the Safari Zone's entrance is the center target"
      (decode (plan "safari_zone_entrance"))
      "safari_center, route 22170 ms";
    case "grass in area 1 is the east target"
      (decode (plan "safari_zone_area_1_east"))
      "safari_east, route 37660 ms";
    case "grass on Route 10 stays grass"
      (decode (plan "route_10"))
      "grass, route none ms";
    case "surfing in the Safari Zone is not ported"
      (decode (plan ~method_:"surf" "safari_zone_area_2_north"))
      "bad_args: wild_rng: the Safari Zone's surf target is not ported, only \
       its grass";
    case "an in-game wait shorter than the route fails"
      (fun () -> timed ~route_ms:(Route.route_ms West) 30000)
      "error: The in-game delay is too short for the Safari Zone Sweet Scent \
       presses.";
    case "an in-game wait past the route and the presses is kept (rounded)"
      (fun () -> timed ~route_ms:(Route.route_ms Center) 40000)
      "ok, in-game 39991";
    case "the North target's last wait is what the route leaves" north_target
      "chansey; wait true; 33 presses";
  ]

let () = Table_test.run "safari_zone_rng" cases
