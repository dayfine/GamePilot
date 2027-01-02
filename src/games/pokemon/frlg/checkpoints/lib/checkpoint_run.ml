open Frlg_readers
module A = Frlg_actions
module PE = Pokemon_engine
module Event_snapshot = PE.Event_snapshot

let ( let* ) = Result.bind

type options = {
  state : string option;
  party : A.Party_roster.t option;
  center : string option;
  grind_cap : int option;
  gait : Frlg_overworld.Route_legs.gait;
  end_check_only : bool;
  program_options : Run_options.t;
  default_frame_model : string;
  rng_reset_mode : A.Rng_reset.mode;
  console_id : string option;
  open_stage : string -> (string option, string) result;
  log : string -> unit;
}

let maps_dir = "third_party/PokemonSimulation/data/games/frlg/maps"

let load_rock_stairs () =
  let asset = Frlg_overworld.Rock_stairs.asset in
  Result.bind (Repo_io.Repo_files.require asset) Frlg_overworld.Rock_stairs.load

let load_all dir =
  let load name = Grid_maps.Map_file.load_runtime ~maps_dir:dir name in
  let rec all acc = function
    | [] -> Ok (List.rev acc)
    | name :: rest -> Result.bind (load name) (fun m -> all (m :: acc) rest)
  in
  let world rock_stairs maps =
    Frlg_overworld.Frlg_steps.world ~edge_stalls:false ~rock_stairs
      ~hidden:(fun o ->
        Frlg_overworld.Scene_only_people.hidden o
        || Frlg_overworld.Scene_removed_people.hidden o)
      (Grid_maps.Connected_maps.create
         (Frlg_overworld.Standard_center.with_rooms maps))
  in
  (* A standard Center's coded room wins over its map file, which is not read. *)
  let names =
    List.filter
      (fun name -> not (Frlg_overworld.Standard_center.is_standard name))
      (Grid_maps.Map_file.runtime_names ~maps_dir:dir)
  in
  Result.bind (load_rock_stairs ()) (fun rock_stairs ->
      Result.map (world rock_stairs) (all [] names))

let load_world () = Result.bind (Repo_io.Repo_files.require maps_dir) load_all

let map_in (w : Frlg_overworld.Frlg_steps.world) name =
  match Grid_maps.Connected_maps.find w.maps name with
  | Some i -> Ok (Grid_maps.Connected_maps.map w.maps i)
  | None -> Error (name ^ ": no map file, and no coded room")

let load_map name = Result.bind (load_world ()) (fun w -> map_in w name)

(* FireRed reckons where the player stands from the start; from anywhere
   outdoors it knows nothing until a Fly lands, and that Fly is the check that
   the save is outdoors (the game will not fly from indoors). *)
let check_start (checkpoint : PE.Plan.checkpoint) =
  match (checkpoint.start, checkpoint.events) with
  | Some (Anywhere _), { kind = Named_action _; way = Some "fly"; _ } :: _ ->
      Ok ()
  | Some (Anywhere _ as start), _ ->
      Error
        ("a checkpoint that starts " ^ PE.Pose.to_string start
       ^ " begins with a fly event")
  | _ -> Ok ()

(* The fork's StoryData has shorter Start menus too (AutoStoryTable.cpp);
   FireRed finds a row by its name, so it plays all three alike. *)
let menus = [ "full"; "before_pokemon"; "before_pokedex" ]

let check_menu (plan : PE.Plan.t) =
  let menu = Json_field.string_opt ~where:"execution." "menu" plan.execution in
  if plan.game <> "frlg" then
    Error ("the plan is for " ^ plan.game ^ ", not frlg")
  else
    Result.bind menu (function
      | Some m when not (List.mem m menus) ->
          Error (Printf.sprintf "execution.menu %S is no Start menu" m)
      | _ -> Ok ())

(* Species names: loaded only when a condition reads the Pokédex or party. *)
let read_species () =
  let* p = Repo_io.Repo_files.require Frlg_text.Data_files.species_names_eng in
  Frlg_text.Species_names.load p

let check_each f =
  List.fold_left (fun ok c -> Result.bind ok (fun () -> f c)) (Ok ())

let check_species_conditions conditions =
  if not (List.exists A.Skip_conditions.reads_species conditions) then Ok ()
  else
    let* species = read_species () in
    check_each (A.Skip_conditions.check species) conditions

let check_skip_conditions (checkpoint : PE.Plan.checkpoint) =
  let conditions = PE.Plan.all_flags checkpoint.events in
  let* () = check_each A.Skip_conditions.check_syntax conditions in
  let* () =
    A.Skip_conditions.check_on_map ~fly_maps:Frlg_places.Place_table.fly_maps
      conditions
  in
  check_species_conditions conditions

let check_plan (plan : PE.Plan.t) =
  let* () = check_menu plan in
  let* () = check_start plan.checkpoint in
  check_skip_conditions plan.checkpoint

let start_of (checkpoint : Pokemon_engine.Plan.checkpoint) =
  match checkpoint.start with
  | Some (Grid { map; tiles = [ tile ]; facing }) ->
      Some
        ({ at_map = map; at_tile = tile; faces = facing }
          : Pokemon_engine.Pose.observed)
  | _ -> None

let reload state () =
  match state with
  | Some path ->
      ignore (Effects.load_state path);
      Ok ()
  | None ->
      Error
        (Pokemon_engine.Failure.cause ~repeats:true "no_state"
           "no start state to reload")

let lookup_center town =
  match Frlg_places.Place_table.load () with
  | Error e -> Error e
  | Ok table ->
      Result.map Option.some (Frlg_places.Place_table.center_nurse table town)

let resolve_center = function
  | None -> Ok None
  | Some town -> lookup_center town

let bad_center (plan : Pokemon_engine.Plan.t) msg : Pokemon_engine.Failure.t =
  {
    checkpoint_id = plan.checkpoint.checkpoint_id;
    event_index = 0;
    event_id = "center";
    reason =
      Handler (Pokemon_engine.Failure.cause ~repeats:true "bad_center" msg);
  }

let config options ~center world : A.Checkpoint_game.config =
  {
    world;
    gait = options.gait;
    flee = Flee_wild.flee ~log:options.log;
    flags = A.Skip_conditions.read_once ~log:options.log;
    party = options.party;
    grind_cap = options.grind_cap;
    center;
    reload = reload options.state;
    program_options = options.program_options;
    default_frame_model = options.default_frame_model;
    rng_reset_mode = options.rng_reset_mode;
    console_id = options.console_id;
    open_stage = options.open_stage;
    log = options.log;
  }

(* End-check only: no events, and no end position (FireRed reckons it from
   the walks, so with none it would be the start's). *)
let to_run options ~end_at (plan : Pokemon_engine.Plan.t) =
  if options.end_check_only then ({ plan.checkpoint with events = [] }, None)
  else (plan.checkpoint, end_at)

let capped_postconditions ~grind_cap (plan : PE.Plan.t) =
  let p = PE.Postconditions.stated plan.postconditions in
  match grind_cap with
  | None -> (p, [])
  | Some cap ->
      let capped what = Printf.sprintf "%s (grind capped at %d)" what cap in
      let skipped_knows ({ species; moves } : PE.Postconditions.knows) =
        capped (Printf.sprintf "knows %s %s" species (String.concat ", " moves))
      and skipped_level ({ species; min } : PE.Postconditions.level) =
        capped (Printf.sprintf "level %s at least %d" species min)
      in
      ( { p with knows = []; levels = [] },
        List.map skipped_knows p.knows @ List.map skipped_level p.levels )

type from_event = { range : Engine_run.Event_range.t; kept : PE.Saved.t }
type keep_event_state = index:int -> PE.Plan.event -> PE.Saved.t -> unit

let kept_start_line (start : Pokemon_engine.Postcondition_check.start) =
  let items =
    List.map (fun (i, n) -> Printf.sprintf ", %s x%d" i n) start.start_items
  and count what = function
    | Some n -> Printf.sprintf ", %s %d" what n
    | None -> ""
  in
  "[Postcondition] the checkpoint's start, kept with the event's state, not \
   re-read:"
  ^ count "money $" start.start_money
  ^ count "coins" start.start_coins
  ^ count "caught" start.start_caught
  ^ String.concat "" items

(* What a promise of a change is checked against: read now, at the
   checkpoint's start, or on a partial run what was kept with the event's
   state (never re-read at the event). *)
let start_reads options ~from_event checked =
  match from_event with
  | _ when options.end_check_only ->
      Pokemon_engine.Postcondition_check.nothing_at_start
  | Some { kept; _ } ->
      options.log (kept_start_line kept.Pokemon_engine.Saved.start);
      kept.start
  | None -> Postcondition_reads.at_start ~log:options.log checked

(* The first event's pose: kept, given, or the start if [assume_start]. *)
let start_pose ?at ~assume_start (plan : Pokemon_engine.Plan.t) = function
  | Some { kept; _ } -> kept.Pokemon_engine.Saved.at
  | None when Option.is_some at || not assume_start -> at
  | None -> start_of plan.checkpoint

(* [on_event], and the state kept at each event reached cleanly with what
   [kept ()] says then. *)
let keeping_states ?on_event ~keep ~first
    (checkpoint : Pokemon_engine.Plan.checkpoint) kept =
  let tracker = Event_snapshot.tracker ~first in
  fun index progress ->
    (match keep with
    | Some keep when Event_snapshot.hear tracker index progress ->
        keep ~index (List.nth checkpoint.events index) (kept ())
    | _ -> ());
    Option.iter (fun f -> f index progress) on_event

let log_skipped log id s =
  log (Printf.sprintf "[Postcondition] %s %s: skipped" id s)

(* The overworld's probes stay subscribed through the run; a walk, a menu
   action and a battle add their own. [end_at] is where the walks reckon the
   player: FireRed reads no position. *)
let run_with_center ?at ~assume_start ?end_at ?on_event ?on_saved ?on_flag_held
    ~actions ?from_event ?keep_event_state ?kept_party options ~center world
    (plan : PE.Plan.t) =
  Option.iter (fun s -> ignore (Effects.load_state s)) options.state;
  let game =
    A.Checkpoint_game.create ~events:plan.checkpoint.events ?kept_party
      (config options ~center world)
      ~start:(start_pose ?at ~assume_start plan from_event)
  in
  let checkpoint, end_at = to_run options ~end_at plan in
  let checked, skipped =
    capped_postconditions ~grind_cap:options.grind_cap plan
  in
  List.iter (log_skipped options.log plan.checkpoint.checkpoint_id) skipped;
  Effects.with_probes Screen_facts.probes (fun () ->
      let start = start_reads options ~from_event checked in
      let observe promised =
        { (Postcondition_reads.observe ~log:options.log promised) with start }
      in
      let events = Option.map (fun f -> f.range) from_event in
      let first =
        Option.fold ~none:0 ~some:(fun f -> f.range.first) from_event
      in
      let game =
        Caller_hooks.add ?on_saved ?on_flag_held ~actions
          (A.Checkpoint_game.game game)
      in
      let snap () = { Pokemon_engine.Saved.start; at = game.position () } in
      let on_event =
        keeping_states ?on_event ~keep:keep_event_state ~first checkpoint snap
      in
      let end_at = Option.map (fun g -> Pokemon_engine.Pose.Grid g) end_at in
      let end_state =
        Option.map (fun p -> (p, observe)) (PE.Postconditions.at_end checked)
      in
      Pokemon_engine.Runner.run ?end_at ?end_state ~on_event ?events
        ~require_start:(Start_check.required ~assume_start checkpoint.start)
        game checkpoint
      |> Result.map (fun () -> game.position ()))

let run ?at ?(assume_start = true) ?end_at ?on_event ?on_saved ?on_flag_held
    ?(actions = []) ?from_event ?keep_event_state ?kept_party options world plan
    =
  Result.bind
    (Result.map_error (bad_center plan) (resolve_center options.center))
    (fun center ->
      run_with_center ?at ~assume_start ?end_at ?on_event ?on_saved
        ?on_flag_held ~actions ?from_event ?keep_event_state ?kept_party options
        ~center world plan)

let goal_holds ~log ~id (goal : Pokemon_engine.Postconditions.t) =
  let module C = Pokemon_engine.Postcondition_check in
  Effects.with_probes Screen_facts.probes (fun () ->
      let results = C.check goal (Postcondition_reads.observe ~log goal) in
      List.iter (fun line -> log ("[Goal] " ^ line)) (C.log_lines id results);
      results <> [] && C.unmet results = [])
