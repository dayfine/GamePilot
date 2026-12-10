open Frlg_overworld
open Checkpoint_state
open Checkpoint_battles
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

let route_from w (at : Pokemon_engine.Pose.observed) target =
  Result.bind (Route_target.place_of w at) (fun from ->
      Route_target.plan w ~from ~facing:at.faces target
      |> Result.map (fun legs -> (from, legs)))

(* A walk tile where two trainers see the player (e.g. Kindle Road's joggers)
   can start a second battle before the first settles to a quiet overworld;
   keep fighting until the overworld goes quiet (capped so a loop fails). *)
let max_chained_trainers = 4

let rec fight_chain ~log ~play n =
  match play () with
  | Error (e : Failure.cause) when e.code = "battle" && n < max_chained_trainers
    ->
      log
        (Printf.sprintf
           "Route: another trainer started a battle (%d/%d); fighting." (n + 1)
           max_chained_trainers);
      fight_chain ~log ~play (n + 1)
  | res -> res

(* After a trainer battle every member with a status badge gets a Full Heal:
   a poison left on would take HP on every step and every later turn, and the
   catching leads must start a catch healthy. HP is left to the plan's heals. *)
let status_cure : Party_heal.config =
  {
    slots = None;
    status_item = "full-heal";
    hp_item = None;
    hp_threshold = Party_heal.default_hp_threshold;
    revive_item = "revive";
  }

let cure_statuses t =
  let steps = Party_heal.live_game_steps ~log:t.config.log in
  let cure () = ignore (Party_heal.run steps status_cure) in
  Menu_input.run cure

(* A trainer battle on the walk: the attackers chosen from the party read
   before it ([party]), or, with none read, the lead's moves in slot order;
   then the statuses it left are cured. *)
let fight_trainer t party () =
  let fight script =
    let play () =
      Trainer_battles.play ?script ~log:t.config.log ~fight:(battle t)
        ~battles:1 ()
    in
    Result.bind (fight_chain ~log:t.config.log ~play 1) (fun () ->
        cure_statuses t)
  in
  match party with
  | None -> fight None
  | Some party ->
      Result.bind (Trainer_attackers.plan party) (fun plan ->
          fight (Some (Trainer_battles.damage_script plan)))

let walker ?party ?(watch_trainers = false) ?(world_of = Fun.id) ?gait t :
    Route_walk.t =
  {
    world = world_of t.world;
    gait = Option.value gait ~default:t.config.gait;
    flee = t.config.flee;
    fight_trainer = fight_trainer t party;
    watch_trainers;
    walked = t.walked;
    flash_delay_ms =
      Frlg_overworld.Walk_interrupts.wild_flash_delay_ms
        ~console:(t.config.default_frame_model = "switch");
    log = t.config.log;
  }

(* A walk that fights trainers reads the party's moves first: once a battle
   has started, the summaries cannot be read. A read is kept for the next such
   walk until an event that may change the moves forgets it
   (Checkpoint_state.forget_party_moves): over a minute on the console. *)
let party_for ~watch_trainers t =
  match (watch_trainers, t.party_moves) with
  | false, _ -> Ok None
  | true, Some party ->
      t.config.log
        "Party: the moves as read before, nothing changed them since.";
      Ok (Some party)
  | true, None ->
      Result.map
        (fun party ->
          t.party_moves <- Some party;
          Some party)
        (Trainer_attackers.read ~log:t.config.log)

let arrived t (ended : Route_walk.at) =
  t.at <- Some (Route_target.observed_of t.world ended.place ended.facing)

let walk_legs ?gait ~watch_trainers ~world_of t
    (at : Pokemon_engine.Pose.observed) (place, legs) =
  Result.bind (party_for ~watch_trainers t) (fun party ->
      Route_walk.walk
        (walker ?party ~watch_trainers ~world_of ?gait t)
        { place; facing = at.faces }
        legs)

let walk_from ?gait ?(watch_trainers = false) ?(avoid_holes = true) t
    (at : Pokemon_engine.Pose.observed) target =
  let world_of w = Frlg_steps.with_avoid_holes w ~avoid_holes in
  match route_from (world_of t.world) at target with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok route ->
      Result.map (arrived t)
        (walk_legs ?gait ~watch_trainers ~world_of t at route)

let no_position = Failure.cause "position_unknown" "no position to walk from"

let walk_to ?gait ?watch_trainers ?avoid_holes t
    (target : Pokemon_engine.Pose.grid) =
  match t.at with
  | None -> Error no_position
  | Some at -> walk_from ?gait ?watch_trainers ?avoid_holes t at target

let route_outdoors w (at : Pokemon_engine.Pose.observed) =
  Result.bind (Route_target.place_of w at) (fun from ->
      Route_target.plan_outdoors w ~from ~facing:at.faces
      |> Result.map (fun legs -> (from, legs)))

let walk_outdoors_from t at =
  match route_outdoors t.world at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok route ->
      Result.map (arrived t)
        (walk_legs ~watch_trainers:false ~world_of:Fun.id t at route)

let walk_outdoors t =
  match t.at with
  | None -> Error no_position
  | Some at -> walk_outdoors_from t at

(* The plan's [step] (Route_step.step). *)
let step_from t (at : Pokemon_engine.Pose.observed) direction =
  match Route_target.place_of t.world at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok place ->
      Route_step.step (walker t) { place; facing = at.faces } direction

let step t event direction =
  Result.bind (Option.to_result ~none:no_position t.at) (fun at ->
      step_from t at direction)
  |> Result.map (arrived t)
  |> declared t event

(* The plan's [legs] (Fixed_legs), walked as a route is. *)
let fixed_route w (at : Pokemon_engine.Pose.observed) legs =
  match Route_target.place_of w at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok from ->
      Fixed_legs.plan w ~from legs
      |> Result.map (fun walk -> (from, walk))
      |> Result.map_error (Failure.cause ~repeats:true "bad_legs")

let walk_fixed_legs ?gait t legs =
  let* at = Option.to_result ~none:no_position t.at in
  let* route = fixed_route t.world at legs in
  Result.map (arrived t)
    (walk_legs ?gait ~watch_trainers:false ~world_of:Fun.id t at route)
