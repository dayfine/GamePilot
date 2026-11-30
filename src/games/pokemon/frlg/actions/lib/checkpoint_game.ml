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
  field_move_users : Field_move_memory.t;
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
    field_move_users = t.config.field_move_users;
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

let memory t = t.config.field_move_users

(* The outcome, the remembered field move users forgotten first when [why]
   names a change the event may have made to a member's slot or moves. *)
let forgetting t why outcome =
  Option.iter
    (fun why -> Field_move_memory.forget ~log:t.config.log ~why (memory t))
    why;
  outcome

(* A battle the player fights: its EXP may teach a move in place of another
   (Level_up); a scene may start one. A switch in it is not kept (FireRed
   puts the party back in field order: Field_move_memory). *)
let changes_party (event : Pokemon_engine.Plan.event) =
  match event.kind with
  | Game (Route { fight_trainers = true; _ }) -> Some "after trainer battles"
  | Game (Train _) | Game (Battle _) -> Some ("after battle " ^ event.id)
  | Scene -> Some ("after scene " ^ event.id)
  | _ -> None

(* A save that passed puts what is remembered in the save. *)
let saving t outcome =
  if Result.is_ok outcome then Field_move_memory.saved (memory t);
  outcome

let run_own t event : Pokemon_engine.Pokemon_action.t -> _ = function
  | Route route ->
      regrowing t (fun () ->
          walk_to ~watch_trainers:route.fight_trainers t route.target)
  | Step direction -> step t event direction
  | Train battles -> train t event battles
  | Battle { may_lose } -> story_battle t event may_lose
  | _ -> run_builtin t event

let run_own_forgetting t event action =
  forgetting t (changes_party event) (run_own t event action)

let run_builtin_forgetting t (event : Pokemon_engine.Plan.event) =
  let outcome = forgetting t (changes_party event) (run_builtin t event) in
  match event.kind with Save -> saving t outcome | _ -> outcome

(* After a game action, passed or failed, what it may have changed
   (Field_move_memory.after_action). *)
let remembering (name, (handler : Pokemon_engine.Game.game_action)) t =
  ( name,
    fun event args ->
      let outcome = handler event args in
      Field_move_memory.after_action ~log:t.config.log (memory t) name
        ~passed:(Result.is_ok outcome);
      outcome )

(* A game action as the run sees it: the party read first when needed, the
   declared pose adopted, the field move users updated. *)
let game_action t a =
  remembering (Party_reading.guard t.reading (adopting t a)) t

let reload t () =
  Field_move_memory.forget ~log:t.config.log ~why:"reload" (memory t);
  t.config.reload ()

let game t : Pokemon_engine.Game.t =
  {
    run_own = run_own_forgetting t;
    run_builtin = run_builtin_forgetting t;
    game_actions =
      List.map (game_action t)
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
    save =
      (fun () ->
        saving t (Menu_input.run (Heal_and_save.save ~log:t.config.log)));
    reload = reload t;
    log = t.config.log;
  }
