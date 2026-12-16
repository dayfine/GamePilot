module M = Menu_input
module Shiny = Frlg_readers.Shiny_encounter_reader

let read_lead ~log () =
  Menu_step.result
    (Party_summary.read_slot ~log
       ~read_level:(fun _ -> true)
       ~read_moves:(fun _ -> true)
       ~slot:1)

(* The row as the battle's bag counts it, from the pocket's top; the bag
   closed back to the overworld as {!Bag_items.count} closes it. *)
let ball_row ~log ball =
  Menu_step.result (fun () ->
      Bag_items.open_pocket_top Frlg_readers.Bag_screen.Poke_balls;
      let row = Bag_items.list_row ball in
      M.close "the bag" Frlg_readers.Bag_screen.bag_open;
      M.await_fade_in ~code:"not_closed" "the overworld after the bag";
      M.settle_closed ~label:"ball row" ~log;
      row)

(* The roamer's route off its AREA page; an unread page searches anyway. *)
let roamer_route ~log ~species () =
  match Roamer_area.route ~log species with
  | Ok route -> route
  | Error cause ->
      log ("Roamer: " ^ Pokemon_engine.Failure.cause_to_string cause);
      None

let find_roamer ~log ~fly_slot ~species ~from_fly_spot : Roamer_catch.found =
  let reading = ref None in
  let config : Roamer_search.config =
    { fly_slot; repels = []; roamer_route = Some (roamer_route ~log ~species) }
  in
  if not (Roamer_search.search ~from_fly_spot ~log config ~reading ()) then
    No_battle
  else
    match !reading with
    | Some { verdict = Shiny.Shiny; _ } ->
        Summary_shiny_check.keep_shiny_frame ~log ~species "encounter";
        Shiny_intro
    | Some { verdict = Shiny.Not_shiny; _ } -> Plain_intro
    | Some { verdict = Shiny.Unknown; _ } | None -> Unread_intro

(* The name as the battle shows it (pret's species_names.h). *)
let shown_name species =
  match List.assoc_opt species (Text_data.species_names ()) with
  | Some name -> name
  | None -> String.uppercase_ascii species

(* A watch that does not draw leaves the flight unread: the catch reloads. *)
let flight_watch ~log ~species =
  match Foe_flight.make ~shown_name:(shown_name species) with
  | Ok flight -> Some flight
  | Error why ->
      log ("Roamer: the flight's line cannot be watched: " ^ why);
      None

let status_slot (policy : Pokemon_catch.Catch_state.policy) =
  Option.fold ~none:0
    ~some:(fun (s : Pokemon_catch.Catch_state.role_config) -> s.move_slot)
    policy.status_setter

let catch_steps ~log ~foe_flight ~out policy config =
  Roamer_catch.stopping_at_status_out ~status_slot:(status_slot policy) ~out
    (Battle_catch_steps.make ?foe_flight ~log config)

let catch ~log ~species ~fled ~fled_asleep ~out ~ball_row ~decide policy =
  let config =
    {
      (Battle_catch_steps.config_for policy) with
      bag = { Battle_catch_steps.ball_row };
    }
  in
  let foe_flight = flight_watch ~log ~species in
  let steps = catch_steps ~log ~foe_flight ~out policy config in
  let outcome =
    Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
        Pokemon_catch.Catch_runner.run ~log ~decide steps policy)
  in
  fled := Option.fold ~none:false ~some:Foe_flight.fled foe_flight;
  fled_asleep := Option.bind foe_flight Foe_flight.fled_asleep;
  outcome

let make ~log ~reset_mode ~fly_slot ~species : Roamer_catch.game_steps =
  let fled = ref false and fled_asleep = ref None and out = ref false in
  {
    read_lead = read_lead ~log;
    ball_row = ball_row ~log;
    find_roamer = find_roamer ~log ~fly_slot ~species;
    catch = catch ~log ~species ~fled ~fled_asleep ~out;
    foe_fled = (fun () -> !fled);
    foe_fled_asleep = (fun () -> !fled_asleep);
    status_move_out = (fun () -> !out);
    finish_catch = (fun () -> Capture_steps.finish_catch ~log Party);
    finish_run =
      (fun () -> Menu_step.result (fun () -> M.settle_closed ~label:"run" ~log));
    shiny_at =
      (fun slot -> Option.is_some (Wild_rng_steps.shiny_at ~log ~species slot));
    hand_over = Rng_reset.hand_over ~log reset_mode;
    log;
  }
