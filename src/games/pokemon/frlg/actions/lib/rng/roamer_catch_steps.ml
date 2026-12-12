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

let find_roamer ~log ~fly_slot ~species () : Roamer_catch.found =
  let reading = ref None in
  let config : Roamer_search.config =
    { fly_slot; repels = []; roamer_route = Some (roamer_route ~log ~species) }
  in
  if not (Roamer_search.search ~log config ~reading ()) then No_battle
  else
    match !reading with
    | Some { verdict = Shiny.Shiny; _ } ->
        Summary_shiny_check.keep_shiny_frame ~log ~species "encounter";
        Shiny_intro
    | Some { verdict = Shiny.Not_shiny; _ } -> Plain_intro
    | Some { verdict = Shiny.Unknown; _ } | None -> Unread_intro

let catch ~log ~ball_row policy =
  let config =
    {
      (Battle_catch_steps.config_for policy) with
      bag = { Battle_catch_steps.ball_row };
    }
  in
  Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
      Pokemon_catch.Catch_runner.run ~log
        (Battle_catch_steps.make ~log config)
        policy)

let make ~log ~reset_mode ~fly_slot ~species : Roamer_catch.game_steps =
  {
    read_lead = read_lead ~log;
    ball_row = ball_row ~log;
    find_roamer = find_roamer ~log ~fly_slot ~species;
    catch = catch ~log;
    finish_catch = (fun () -> Capture_steps.finish_catch ~log Party);
    shiny_at = Wild_rng_steps.shiny_at ~log ~species;
    hand_over = Rng_reset.hand_over ~log reset_mode;
    log;
  }
