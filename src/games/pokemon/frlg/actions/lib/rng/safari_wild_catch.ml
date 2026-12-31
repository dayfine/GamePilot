module Route = Frlg_rng.Safari_zone_route

type catch_end = Caught | Got_away | Catch_failed of string

type game_steps = {
  enter_zone : unit -> unit;
  find_encounter : unit -> bool;
  read_species : unit -> string option;
  flee : unit -> bool;
  catch : unit -> catch_end;
  finish_catch : unit -> bool;
  log : string -> unit;
}

type end_ = All_caught | No_encounter | Out_of_encounters | Failed of string
type result = { end_ : end_; encounters : int }

let end_name = function
  | All_caught -> "all_caught"
  | No_encounter -> "no_encounter"
  | Out_of_encounters -> "out_of_encounters"
  | Failed _ -> "failed"

let caught steps =
  if steps.finish_catch () then Some All_caught
  else Some (Failed "the catch did not return to the overworld")

let turns steps ~encounters =
  match steps.catch () with
  | Caught -> caught steps
  | Got_away ->
      steps.log (Printf.sprintf "Safari: encounter %d got away." encounters);
      None
  | Catch_failed why -> Some (Failed why)

let flee steps s =
  steps.log (Printf.sprintf "Safari: a %s, fleeing." s);
  if steps.flee () then None else Some (Failed "did not get away")

let battle steps ~species ~encounters =
  match steps.read_species () with
  | Some s when s <> species -> flee steps s
  | _ -> turns steps ~encounters

let run steps ~species ~max_encounters =
  steps.enter_zone ();
  let rec go encounters =
    if encounters >= max_encounters then
      { end_ = Out_of_encounters; encounters }
    else if not (steps.find_encounter ()) then
      { end_ = No_encounter; encounters }
    else
      let encounters = encounters + 1 in
      match battle steps ~species ~encounters with
      | Some end_ -> { end_; encounters }
      | None -> go encounters
  in
  go 0

let pace : Route.area -> Grid_geometry.Direction.t = function
  | Center | West -> West
  | East | North -> East

let catch_with ~log ~policy ~config () =
  match
    Battle_catch_steps.with_probes (fun () ->
        Pokemon_catch.Catch_runner.run ~log
          (Battle_catch_steps.make ~log config)
          policy)
  with
  | Caught _ -> Caught
  | No_balls _ | Foe_ended _ | Foe_fainted _ | Got_away _ -> Got_away
  | Paused { reason; _ } | Failed { reason; _ } -> Catch_failed reason

let area_game_steps ~log ~destination (route : Safari_zone_presses.t)
    (plan : Capture_plan.t) ~policy ~config =
  let plan = { plan with pace = pace route.area } in
  let spot = ref (Pacing.on_patch None) in
  let capture = Capture_steps.make ~log ~spot plan in
  {
    enter_zone =
      (fun () ->
        log "Safari: the gate's dialog and the walk to the grass.";
        ignore
          (Effects.submit (Safari_zone_presses.presses route) : Wire.batch_done));
    find_encounter = capture.find_encounter;
    read_species = (fun () -> (capture.read_encounter ()).species);
    flee = capture.flee;
    catch = catch_with ~log ~policy ~config;
    finish_catch = (fun () -> capture.finish_catch destination);
    log;
  }
