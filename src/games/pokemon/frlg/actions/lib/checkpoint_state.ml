open Frlg_overworld

type config = {
  world : Frlg_steps.world;
  gait : Route_legs.gait;
  flee : unit -> (unit, Pokemon_engine.Failure.cause) result;
  flags : string -> bool;
  party : Party_roster.t option;
  grind_cap : int option;
  center : Pokemon_engine.Pose.grid option;
  reload : unit -> (unit, Pokemon_engine.Failure.cause) result;
  program_options : Run_options.t;
  default_frame_model : string;
  rng_reset_mode : Rng_reset.mode;
  console_id : string option;
  open_stage : string -> (string option, string) result;
  log : string -> unit;
}

type t = {
  config : config;
  events : Pokemon_engine.Plan.event list;
  mutable at : Pokemon_engine.Pose.observed option;
  mutable world : Frlg_steps.world;
  party : Party_roster.t ref;
  reading : Party_reading.t;
  mutable party_moves : Room_policy.member list option;
  mutable kept_party : Room_policy.member list;
  walked : Frlg_overworld.Walked_trail.t;
  unsaved_shiny : Unsaved_shiny.t;
}

let create ?(events = []) ?(kept_party = [])
    ?(unsaved_shiny = Unsaved_shiny.create ()) config ~start =
  let reading = Party_reading.create ~log:config.log config.party in
  {
    config;
    events;
    at = start;
    world = config.world;
    party = Party_reading.roster reading;
    reading;
    party_moves = None;
    kept_party;
    walked = Frlg_overworld.Walked_trail.create ();
    unsaved_shiny;
  }

let party t = !(t.party)

let joined_shiny t species =
  t.party := Party_roster.add !(t.party) species;
  Unsaved_shiny.hold t.unsaved_shiny species

(* After an event that passed: its declared pose, when it names one tile. A
   pose with no facing on the tile already reckoned keeps the facing reckoned
   (a Fly's landing faces south). *)
let adopt_declared t (event : Pokemon_engine.Plan.event) =
  let kept map tile =
    match t.at with
    | Some at when at.at_map = map && at.at_tile = tile -> at.faces
    | _ -> None
  in
  match event.declared_after with
  | Some (Grid { map; tiles = [ tile ]; facing }) ->
      let faces = if facing = None then kept map tile else facing in
      t.at <- Some { at_map = map; at_tile = tile; faces }
  | _ -> ()

let map_now t = Option.map (fun at -> at.Pokemon_engine.Pose.at_map) t.at

let lands t at outcome =
  if Result.is_ok outcome then t.at <- Some at;
  outcome

let declared t event = Result.map (fun () -> adopt_declared t event)

let uses_earlier_move_read (event : Pokemon_engine.Plan.event) =
  match (event.kind, event.way) with
  | Game (Battle _), _ | _, Some "setup_battle" -> true
  | _ -> false

let battle_ahead t (event : Pokemon_engine.Plan.event) =
  let rec after : Pokemon_engine.Plan.event list -> _ = function
    | [] -> None
    | e :: later -> if e.id = event.id then Some later else after later
  in
  match after t.events with
  | None -> true
  | Some later ->
      List.exists uses_earlier_move_read
        (Pokemon_engine.Plan.flatten_events later)

let forget_party_moves t =
  t.party_moves <- None;
  t.kept_party <- []

let changing_party t run =
  t.party_moves <- None;
  let outcome = run () in
  t.kept_party <- [];
  outcome

let walk_delays t =
  Frlg_overworld.Walk_interrupts.delays
    ~console:(t.config.default_frame_model = "switch")
