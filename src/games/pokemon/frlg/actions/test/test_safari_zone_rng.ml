(* The Safari Zone's Wild RNG targets: the gate's dialog adds up to the fork's
   20000 ms, each area's walk is planned on PokemonSimulation's Safari maps
   (legs, holds, and grass crossed only at the end), a "grass" plan at a Safari
   Zone location decodes to its area with that walk, and its target is timed
   past the route with Sweet Scent's last Down waiting for the rest. A
   miss is caught by the table of the species it shows. *)

open Frlg_actions
module Route = Frlg_rng.Safari_zone_route
module T = Frlg_rng.Rng_timings
module P = Safari_zone_presses

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let sum steps = List.fold_left (fun ms (s : P.step) -> ms + s.ms) 0 steps
let entrance () = Printf.sprintf "%d=%d" (sum P.entrance) Route.entrance_ms

(* The legs of an area's walk and their time. *)
let walk area () =
  match P.load area with
  | Error e -> "error: " ^ e
  | Ok r ->
      Printf.sprintf "%s; %d ms"
        (String.concat ", "
           (List.map
              (fun (s : P.step) -> Printf.sprintf "%s %d" s.label s.ms)
              r.walk))
        (P.walk_ms r)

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

let route_ms area = P.duration_ms (Result.get_ok (P.load area))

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
        = tgt.timings.ingame_delay_ms - route_ms North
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

(* What a Chansey hunt at [location] does with a shiny of [species] on a save
   that has [open_stage] left for it. *)
let shiny_met ?(location = "safari_zone_area_2_north") ~open_stage species () =
  let t = Result.get_ok (Wild_rng_plan.decode (obj (plan location))) in
  let open_stage _ = open_stage in
  if Wild_rng_steps.keeps_shiny ~log:ignore ~open_stage t species then "kept"
  else "left"

let cases =
  [
    case "a Safari hunt keeps its own species"
      (shiny_met ~open_stage:(Ok None) "chansey")
      "kept";
    case "a Safari hunt keeps another Safari target still needed"
      (shiny_met ~open_stage:(Ok (Some "rhydon")) "rhyhorn")
      "kept";
    case "a Safari hunt leaves another target the save has enough of"
      (shiny_met ~open_stage:(Ok None) "rhyhorn")
      "left";
    case "a Safari hunt leaves another target when the need is not known"
      (shiny_met ~open_stage:(Error "no file") "rhyhorn")
      "left";
    case "a Safari hunt leaves a shiny that is no Safari target"
      (shiny_met ~open_stage:(Ok (Some "nidorino")) "nidorino")
      "left";
    case "off the Safari Zone every shiny is kept"
      (shiny_met ~location:"route_10" ~open_stage:(Ok None) "nidorino")
      "kept";
    case "a Safari miss is caught by the read foe's table"
      (miss_table (Some "exeggcute"))
      "exeggcute";
    case "a Safari miss whose species did not read: the plan's table"
      (miss_table None) "chansey";
    case "a miss off the Safari Zone has no table"
      (miss_table ~location:"route_10" (Some "exeggcute"))
      "none";
    case "the gate's dialog adds up to the fork's entrance time" entrance
      "20000=20000";
    case "Center: west to the wall, north into the grass" (walk Center)
      "west 2 (to wall) 1708, north 3 1307; 3015 ms";
    case "East: along the south and east walls to area 1's grass" (walk East)
      "north 1 433, east 16 (to wall) 5446, north 14 (to wall) 4912, east 2 \
       2240, south 1 (to wall) 1441, east 9 (to wall) 3577, south 2 (to wall) \
       1708, east 13 3977; 23734 ms";
    case "North: to the pond's shore, Surf, across it to area 2's grass"
      (walk North)
      "north 9 (to wall) 3237, east 6 2108, north 2 (to wall) 1708, surf A \
       1500, surf A 1500, surf A 3500, north 5 898, west 7 1504, north 1 1406, \
       north 8 3502, north 2 700; 21563 ms";
    case "West: to the pond's shore, Surf, west to area 3's grass" (walk West)
      "north 9 (to wall) 3237, east 6 2108, north 2 (to wall) 1708, surf A \
       1500, surf A 1500, surf A 3500, west 14 2435, south 1 (to wall) 1739, \
       west 9 (to wall) 3577, north 1 773, west 2 2240, west 11 (to wall) \
       3771, north 7 (to wall) 3043, west 5 (to wall) 2509, south 5 (to wall) \
       2509, west 9 2909, south 2 1040; 40098 ms";
    case "grass at the Safari Zone's entrance is the center target"
      (decode (plan "safari_zone_entrance"))
      "safari_center, route 23015 ms";
    case "grass in area 1 is the east target"
      (decode (plan "safari_zone_area_1_east"))
      "safari_east, route 43734 ms";
    case "grass on Route 10 stays grass"
      (decode (plan "route_10"))
      "grass, route none ms";
    case "surfing in the Safari Zone is not ported"
      (decode (plan ~method_:"surf" "safari_zone_area_2_north"))
      "bad_args: wild_rng: the Safari Zone's surf target is not ported, only \
       its grass";
    case "an in-game wait shorter than the route fails"
      (fun () -> timed ~route_ms:(route_ms West) 30000)
      "error: The in-game delay is too short for the Safari Zone Sweet Scent \
       presses.";
    case "an in-game wait past the route and the presses is kept (rounded)"
      (fun () -> timed ~route_ms:(route_ms Center) 40000)
      "ok, in-game 39991";
    case "the North target's last wait is what the route leaves" north_target
      "chansey; wait true; 39 presses";
  ]

let () = Table_test.run "safari_zone_rng" cases
