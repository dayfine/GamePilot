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
  flee : unit -> unit;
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

let builtin t (event : Pokemon_engine.Plan.event) =
  let log = t.config.log in
  match event.kind with
  | Game (Ready pose) -> walk_to t pose
  | Talk -> Talk.talk ~log ()
  | Answer yes -> Talk.answer ~log ~yes ()
  | Scene -> Talk.scene ~log ()
  | Game Heal -> Menu_input.run (Heal_and_save.heal_at_nurse ~log)
  | Save -> Menu_input.run (Heal_and_save.save ~log)
  | _ ->
      not_implemented
        ("event " ^ event.id ^ " of a kind FireRed does not run yet")

let run_builtin t (event : Pokemon_engine.Plan.event) =
  regrowing t (fun () ->
      let outcome = builtin t event in
      if Result.is_ok outcome then adopt_declared t event;
      outcome)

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

let run_own t event : Pokemon_engine.Pokemon_action.t -> _ = function
  | Route route ->
      regrowing t (fun () ->
          walk_to ~watch_trainers:route.fight_trainers t route.target)
  | Step direction -> step t event direction
  | Train battles -> train t event battles
  | Battle { may_lose } -> story_battle t event may_lose
  | _ -> run_builtin t event

let game t : Pokemon_engine.Game.t =
  {
    run_own = run_own t;
    run_builtin = run_builtin t;
    game_actions =
      List.map
        (fun a -> Party_reading.guard t.reading (adopting t a))
        (("fly", fly t)
        :: ("ferry", ferry t)
        :: ("grind", grind t)
        :: ("capture", capture t)
        :: ("wild_rng", wild_rng t)
        :: ("gift_rng", gift_rng t)
        :: ("static_rng", static_rng t)
        :: ("save_game", save_game t)
        :: ("lift_floor", lift t)
        :: ("prepare_berry_pp", prepare_berry_pp t)
        :: ("mail_glitch_double_battle", double_battle t)
        :: List.map (cutting t) (Game_actions.handlers (action_context t)));
    flag_holds = t.config.flags;
    position = (fun () -> t.at);
    between_rounds = heal t;
    save = (fun () -> Menu_input.run (Heal_and_save.save ~log:t.config.log));
    reload = t.config.reload;
    log = t.config.log;
  }
