open Frlg_overworld
open Checkpoint_state
open Checkpoint_walks
open Checkpoint_travel
open Checkpoint_trees
open Checkpoint_battle_actions
open Checkpoint_rng_actions
module Failure = Pokemon_engine.Failure

type config = Checkpoint_state.config = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Failure.cause) result;
  flags : string -> bool;
  party : Party_roster.t option;
  grind_cap : int option;
  center : Pokemon_engine.Pose.grid option;
  reload : unit -> (unit, Failure.cause) result;
  program_options : Run_options.t;
  default_frame_model : string;
  rng_reset_mode : Rng_reset.mode;
  console_id : string option;
  log : string -> unit;
}

type t = Checkpoint_state.t

let create = Checkpoint_state.create
let party = Checkpoint_state.party

let not_implemented what =
  Error (Failure.cause ~repeats:true "not_implemented" what)

let ready_hp_floor = 0.60
let nurse_hp_floor = 0.25

let lead_ok ~floor (health : Frlg_readers.Party_health.member_health list) =
  match health with
  | m :: _ ->
      let ok_hp = match m.hp_ratio with Some r -> r >= floor | None -> true in
      let ok_status = m.status <> Some Frlg_readers.Party_health.Statused in
      ok_hp && ok_status
  | [] -> true

let ready_heal_cfg : Party_heal.config =
  {
    slots = Some [ 1 ];
    status_item = "full-heal";
    hp_item = Some "potion";
    hp_threshold = ready_hp_floor;
    revive_item = "revive";
  }

let check_lead_needs_nurse steps =
  let health = steps.Party_heal.read_party_health () in
  if lead_ok ~floor:ready_hp_floor health then false
  else (
    ignore (Party_heal.run steps ready_heal_cfg);
    not (lead_ok ~floor:nurse_hp_floor (steps.read_party_health ())))

let walk_and_heal t ~log pose =
  Result.bind (walk_to ~gait:Route_legs.Walking t pose) (fun () ->
      Menu_input.run (Heal_and_save.heal_at_nurse ~log))

let ready t ~log pose =
  let steps = Party_heal.live_game_steps ~log in
  let needs_nurse = ref false in
  let check () = needs_nurse := check_lead_needs_nurse steps in
  Result.bind (Menu_input.run check) (fun () ->
      if !needs_nurse then walk_and_heal t ~log pose
      else (
        log "Ready: lead is healthy; staying put.";
        Ok ()))

let builtin t (event : Pokemon_engine.Plan.event) =
  let log = t.config.log in
  match event.kind with
  | Game (Ready pose) -> ready t ~log pose
  | Talk ->
      ensure_party_moves t;
      if event.way = Some "wanderer" then Talk.talk_wanderer ~log ()
      else Talk.talk ~log ()
  | Answer yes -> Talk.answer ~log ~yes ()
  | Scene -> Talk.scene ~log ()
  | Game Heal -> Menu_input.run (Heal_and_save.heal_at_nurse ~log)
  | Game New_game -> New_game_intro.play ~log ()
  | Game Game_settings -> Game_options.set ~log ()
  | Save -> Menu_input.run (Heal_and_save.save ~log)
  | _ ->
      not_implemented
        ("event " ^ event.id ^ " of a kind FireRed does not run yet")

(* The party's moves read for a walk's trainer battles hold over a walk (its
   battles learn no move and send no member to the PC: Trainer_battles), a
   heal or a save; any other event may change them, so they are read again. *)
let keeps_party_moves (event : Pokemon_engine.Plan.event) =
  match event.kind with Game (Ready _) | Game Heal | Save -> true | _ -> false

let run_builtin t (event : Pokemon_engine.Plan.event) =
  let run () =
    regrowing t (fun () ->
        let outcome = builtin t event in
        if Result.is_ok outcome then adopt_declared t event;
        outcome)
  in
  if keeps_party_moves event then run () else changing_party t run

(* Between loop rounds: to the configured Center's nurse, then the nurse. *)
let heal t () =
  match t.config.center with
  | None -> not_implemented "heal with no Center configured"
  | Some nurse ->
      Result.bind (walk_to t nurse) (fun () ->
          Menu_input.run (Heal_and_save.heal_at_nurse ~log:t.config.log))

(* The game saved from the Start menu, as between loop rounds: what a hard
   reset ({!Effects.reset}) boots from. *)
let save_game t (_ : Pokemon_engine.Plan.event) (_ : Json_field.obj) =
  Game_save.save_game ~log:t.config.log ()

let action_context t : Game_actions.context =
  {
    log = t.config.log;
    party = t.party;
    facing = (fun () -> Option.bind t.at (fun at -> at.faces));
    stocks = Mart_plan.load;
    options = t.config.program_options;
  }

(* A game action that passed leaves the player where its [declared_after]
   says, as the fork's StoryStepRunner takes a step's declared pose when its
   outcome reports none (Engine/Pokemon_StoryStepRunner.cpp). *)
let adopting t (name, (handler : Pokemon_engine.Game.game_action)) =
  let adopted event args =
    regrowing t (fun () ->
        let outcome = handler event args in
        if Result.is_ok outcome then adopt_declared t event;
        outcome)
  in
  (name, adopted)

(* "walk" or "bike" overrides the run's gait (as move_speed in
   PokemonFRLG_AutoStoryItemUse.cpp); any other action uses the run's gait. *)
let event_gait (event : Pokemon_engine.Plan.event) =
  match event.way with
  | Some "walk" -> Some Route_legs.Walking
  | Some "bike" -> Some Route_legs.Bike
  | _ -> None

let walk_route t event (route : Pokemon_engine.Pokemon_action.route) =
  walk_to ?gait:(event_gait event) ~watch_trainers:route.fight_trainers
    ~fight_wild:route.fight_wild ~avoid_holes:route.avoid_holes t route.target

let run_own t event : Pokemon_engine.Pokemon_action.t -> _ = function
  | Route route -> regrowing t (fun () -> walk_route t event route)
  | Legs { legs; fight_wild } ->
      regrowing t (fun () ->
          (if event.way = Some "taps" then walk_tap_legs t legs
           else walk_fixed_legs ?gait:(event_gait event) ~fight_wild t legs)
          |> declared t event)
  | Step direction -> step t event direction
  | Train battles -> changing_party t (fun () -> train t event battles)
  | Battle { may_lose } ->
      let res = story_battle t event may_lose in
      forget_party_moves t;
      res
  | _ -> run_builtin t event

(* The game actions after which the party's moves read for a walk still hold:
   they carry the player elsewhere, save, shop or read, and change no member. *)
let party_moves_kept =
  [
    "fly";
    "ferry";
    "lift_floor";
    "surf";
    "surf_legs";
    "scripted_walk";
    "push_boulder";
    "surf_off";
    "thin_ice_drop";
    "save_game";
    "mart";
    "mart_sell";
    "buy_coins";
    "cut_tree";
    "pick_up_item";
    "read_caught";
    "register_item";
    "talk_check";
  ]
  @ Story_travel.party_moves_kept

let forgetting_moves t (name, (handler : Pokemon_engine.Game.game_action)) =
  if List.mem name party_moves_kept then (name, handler)
  else (name, fun event args -> changing_party t (fun () -> handler event args))

(* A game action as the run sees it: the party read first when needed, the
   declared pose adopted, the moves read for walks forgotten when it may change
   them. *)
let game_action t a =
  Party_reading.guard t.reading (forgetting_moves t (adopting t a))

(* The actions that carry the player elsewhere: Fly, the ferry, a lift, a
   crossing on Surf, a drop through thin ice. *)
let travel_actions t =
  [
    ("fly", fly t);
    ("ferry", ferry t);
    ("lift_floor", lift t);
    ("surf_legs", Surf_legs.run t);
    ("scripted_walk", Scripted_walk.run t);
    ("push_boulder", Strength_push.run t);
    ("surf_off", Surf_off.run t);
    ("thin_ice_drop", Thin_ice_drop.run t);
  ]
  @ Story_travel.actions t

let battle_rng_and_save_actions t =
  [
    ("grind", grind t);
    ("grind_check", Story_grind.check t);
    ("capture", capture t);
    ("nugget_farm", Nugget_farm.run t);
    ("wild_rng", wild_rng t);
    ("gift_rng", gift_rng t);
    ("static_rng", static_rng t);
    ("roamer_catch", roamer_catch t);
    ("save_game", save_game t);
    ("prepare_berry_pp", prepare_berry_pp t);
    ("mail_glitch_double_battle", double_battle t);
  ]

(* [on_map:<map>] from the reckoned position (Skip_conditions.on_map); any
   other flag is the config's game read. *)
let where_now here map =
  match here with
  | Some m when m = map -> "on it"
  | Some m -> "on " ^ m
  | None -> "position unknown"

let faces_route12_snorlax (at : Pokemon_engine.Pose.observed option) =
  match at with
  | Some
      { at_map = "Route12"; at_tile = { x = 14; y = 69 }; faces = Some South }
    ->
      true
  | _ -> false

(* [target_not_fossil] from the run's options, logged. *)
let target_not_fossil t =
  let fossil = Fossil_revival.is_fossil_target t.config.program_options in
  t.config.log
    (Printf.sprintf "[Skip] %s: %s." Fossil_revival.skip_condition
       (if fossil then "the target is a fossil" else "no fossil target"));
  not fossil

let flag_holds t flag =
  match Skip_conditions.on_map_arg flag with
  | None when flag = Fossil_revival.skip_condition -> target_not_fossil t
  | None when flag = Skip_conditions.route12_snorlax_gone ->
      faces_route12_snorlax t.at && t.config.flags flag
  | None -> t.config.flags flag
  | Some map ->
      let here = map_now t in
      t.config.log (Printf.sprintf "[Skip] %s: %s." flag (where_now here map));
      here = Some map

let pose_matches (t : t) = Route_target.pose_matches t.world

(* Move to a checkpoint's declared start when reckoned elsewhere. *)
let move_to_start t : Pokemon_engine.Pose.t -> _ = function
  | Grid target -> regrowing t (fun () -> walk_to t target)
  | Anywhere Outdoors -> regrowing t (fun () -> walk_outdoors t)
  | Zone _ ->
      Error
        (Failure.cause ~repeats:true "cannot_reach_start"
           "cannot walk to a zone start pose")

let game t : Pokemon_engine.Game.t =
  {
    run_own = run_own t;
    run_builtin = run_builtin t;
    game_actions =
      List.map (game_action t)
        (travel_actions t
        @ battle_rng_and_save_actions t
        @ List.map (cutting t) (Game_actions.handlers (action_context t)));
    flag_holds = flag_holds t;
    position = (fun () -> t.at);
    pose_matches = Some (pose_matches t);
    move_to_start = Some (move_to_start t);
    between_rounds = heal t;
    save = (fun () -> Menu_input.run (Heal_and_save.save ~log:t.config.log));
    reload =
      (fun () ->
        forget_party_moves t;
        t.config.reload ());
    log = t.config.log;
  }
