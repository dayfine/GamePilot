open Live_run
open Engine_series
module Trials = Engine_run.Checkpoint_trials
module Story = Sv_autostory.Story_checkpoint
module New_game_event = Sv_autostory.New_game_event
module Live_new_game = Sv_autostory.Live_new_game
module Live_settings = Sv_autostory.Live_change_settings
module Live_map_tutorial = Sv_autostory.Live_map_tutorial
module Live_pick_starter = Sv_autostory.Live_pick_starter
module Live_walk_and_talk = Sv_autostory.Live_walk_and_talk

let ( let* ) = Result.bind

let read_plan file =
  let* plan = Sv_engine.Plan_decode.load file in
  if plan.game = "sv" then Ok plan
  else Error (file ^ ": expected an SV checkpoint")

let load_plan ~plan_dir id =
  let* plan = read_plan (Plan_folder.plan_file ~plan_dir id) in
  if plan.checkpoint.checkpoint_id = id then Ok plan
  else Error (id ^ ": checkpoint id differs from filename")

let load_title ~plan_dir id =
  let* plan = load_plan ~plan_dir id in
  Ok (id, plan.checkpoint.title)

(* What a run reads before the console is claimed. *)
type inputs = {
  l_stick_png : string;
  options : Run_options.t;
  new_game : (Sv_actions.New_game_choices.t * Live_new_game.templates) list;
  settings : Live_settings.templates;
  map_tutorial : Live_map_tutorial.templates;
  overworld : Sv_autostory.Live_overworld.templates;
  starter : Sv_actions.Starter_choice.t;
}

(* 00.00-new-game launches the game from HOME; the rest start in it. *)
let start_screen (checkpoint : Sv_engine.Plan.checkpoint) =
  if New_game_event.starts_from_home checkpoint then
    Switch.Initial_screen.In_game_or_home
  else In_game_read_only

let failed ~repeats ~at ~reason = Error Daemon_run.{ repeats; at; reason }

let result_of =
  Result.map_error (fun (f : Daemon_run.failed) -> (f.at, f.reason))

let trial_of = function
  | Ok () -> Trials.Passed
  | Error (f : Daemon_run.failed) ->
      Trials.Failed { at = f.at; repeats = f.repeats }

let play_new_game inputs ~log ~(backend : Wire.backend) choices =
  match List.assoc_opt choices inputs.new_game with
  | Some templates ->
      Live_new_game.run ~picture:backend.viewport ~log templates choices
  | None ->
      Error
        (Engine_run.Failure.cause ~repeats:true "bad_args"
           "new_game: its choices were not checked before the run")

(* A checkpoint of {!Sv_autostory.Walk_and_talk}'s events holds their probes
   from the first to the last. *)
let holding_walk_probes inputs checkpoint ~(backend : Wire.backend) play =
  if Story.walks_and_talks checkpoint then
    Live_walk_and_talk.holding_probes ~picture:backend.viewport inputs.overworld
      play
  else play ()

let run_checkpoint inputs ~save_end checkpoint ~log ~backend report =
  let run ~on_event =
    holding_walk_probes inputs checkpoint ~backend @@ fun () ->
    Story.run ~on_event ~save_end ~log ~backend ~l_stick_png:inputs.l_stick_png
      ~options:inputs.options
      ~new_game:(play_new_game inputs ~log ~backend)
      ~change_settings:(fun () ->
        Live_settings.run ~picture:backend.viewport ~log inputs.settings)
      ~map_tutorial:(fun () ->
        Live_map_tutorial.run ~picture:backend.viewport ~log inputs.map_tutorial)
      ~pick_starter:(fun () ->
        Live_pick_starter.run ~picture:backend.viewport ~log inputs.overworld
          inputs.starter)
      ~rescue_legendary:
        (Sv_autostory.Live_rescue_legendary.run ~picture:backend.viewport ~log)
      ~walk_and_talk:
        (Live_walk_and_talk.run ~picture:backend.viewport ~log inputs.overworld)
      ~save:(Sv_autostory.Live_tutorial_save.run ~picture:backend.viewport ~log)
      checkpoint
  in
  match Sv_engine.Plan_watch.run ~mode:"testing" report run with
  | Ok () -> Ok ()
  | Error failure ->
      failed
        ~repeats:(Sv_engine.Failure.repeats failure)
        ~at:failure.event_id
        ~reason:(Sv_engine.Failure.reason_to_string failure.reason)

let run_trial inputs ~save_end ~runs_dir daemons (plan : Sv_engine.Plan.t)
    (trial : Series_chain.trial) =
  let checkpoint = plan.checkpoint in
  Ok
    (Switch_series.run_attempt ~daemons ~runs_dir
       ~checkpoint_id:checkpoint.checkpoint_id ~n:trial.number ~attempt:1
       ~already_at_start:(Series_chain.trial_already_at_start trial ~attempt:1)
       ~expectation:(start_screen checkpoint)
       ~create_report:(fun () -> Sv_engine.Plan_watch.create checkpoint)
       ~failed ~result_of
       (run_checkpoint inputs ~save_end checkpoint))

let run_plans ~save_end ~runs_dir ~policy inputs plans daemons =
  Series_runner.run_testing ~policy ~now_ms:Run_record.now_ms ~log:print_endline
    ~entry_id:(fun (p : Sv_engine.Plan.t) -> p.checkpoint.checkpoint_id)
    ~run_trial:(run_trial inputs ~save_end ~runs_dir daemons)
    ~trial_of plans

let opening_policy runs =
  let* policy = Trials.policy ?runs Trials.Testing in
  if policy.runs = 1 then Ok policy
  else
    Error
      "SV opening precedes the first save: each trial needs a separately \
       prepared new game"

let read_prompt () =
  Repo_io.Repo_files.read_bytes Sv_readers.Left_stick_prompt.template_path

let new_game_templates ~game choices =
  Result.map
    (fun t -> (choices, t))
    (Live_new_game.read_templates ~game choices)

let picks_starter (p : Sv_engine.Plan.t) =
  List.exists
    (fun (e : Sv_engine.Plan.event) ->
      match (e.kind, e.way) with
      | Named_action _, Some "pick_starter" -> true
      | _ -> false)
    p.checkpoint.events

let refused_starter =
  "--options starter: no checkpoint in this run picks the starter; an option \
   that would do nothing is refused, not ignored."

(* The option naming the game's language (the new game's list pick). *)
let language_key = "language"

(* The game's language for the checkpoints after the new game, whose readers
   match its text: the [language] option, English when not given. *)
let game_language options =
  Option.value ~default:Sv_actions.New_game_choices.default.language
    (Run_options.find options language_key)

(* The languages whose game text the checkpoints after the new game can read:
   their Options, map and overworld templates exist only for these. *)
let text_languages = [ "en"; "zh-Hant" ]

(* The language the checkpoints' templates are read in. A run of new games
   only reads no game text, so any language plays it (its templates are read
   in English and never used); a later checkpoint needs a language in
   {!text_languages}. *)
let text_language options plans =
  let language = game_language options in
  if List.mem language text_languages then Ok language
  else if
    List.for_all
      (fun (p : Sv_engine.Plan.t) ->
        New_game_event.starts_from_home p.checkpoint)
      plans
  then Ok Sv_actions.New_game_choices.default.language
  else
    Error
      (Printf.sprintf
         "--options language=%s: the checkpoints after 00.00-new-game read the \
          game's text, and only %s have their templates yet; run \
          00.00-new-game alone in %s"
         language
         (String.concat " and " text_languages)
         language)

(* Options every checkpoint may use: the game's language and the starter. *)
let run_wide = [ language_key; Sv_actions.Starter_choice.key ]

let refused_new_game_options =
  "--options game, look and name are 00.00-new-game's choices, and this series \
   has no new game: start it at 00.00-new-game, or drop them (language is \
   given to every checkpoint, the game's text language)"

(* An option no checkpoint of the run would use is refused. *)
let check_refused ~options ~choices plans =
  let new_game_keys =
    List.filter
      (fun (k, _) -> not (List.mem k run_wide))
      (Run_options.pairs options)
  in
  if choices = [] && new_game_keys <> [] then Error refused_new_game_options
  else if
    Sv_actions.Starter_choice.given options
    && not (List.exists picks_starter plans)
  then Error refused_starter
  else Ok ()

(* Each new game's choices checked and its templates read. *)
let read_inputs ~options (plans : Sv_engine.Plan.t list) =
  let* l_stick_png = read_prompt () in
  let* found =
    Engine_expand.Table_decode.all_ok
      (List.map
         (fun (p : Sv_engine.Plan.t) ->
           New_game_event.of_checkpoint ~options p.checkpoint)
         plans)
  in
  let choices = List.filter_map Fun.id found in
  let* () = check_refused ~options ~choices plans in
  let* starter = Sv_actions.Starter_choice.of_options options in
  let* game = Sv_actions.Game_choice.of_options options in
  let* new_game =
    Engine_expand.Table_decode.all_ok
      (List.map (new_game_templates ~game) choices)
  in
  let* language = text_language options plans in
  let* settings = Live_settings.read_templates ~language in
  let* map_tutorial = Live_map_tutorial.read_templates ~language in
  let* overworld = Sv_autostory.Live_overworld.read_templates ~language in
  Ok
    {
      l_stick_png;
      options;
      new_game;
      settings;
      map_tutorial;
      overworld;
      starter;
    }

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* () = Run_flags.require_testing_only ~game:"SV" f in
  let* policy = opening_policy f.runs in
  let* viewport = viewport in
  let* range =
    Plan_folder.select_optional_range ~plan_dir ~from_id:f.from_id
      ~to_id:f.to_id
  in
  let* plans = Plan_folder.load_all ~load:load_plan ~plan_dir range.selected in
  let* backend = Run_flags.daemon_backend f Testing in
  let* () = Run_flags.require_switch ~game:"SV" backend in
  let* inputs = read_inputs ~options plans in
  let info =
    Run_flags.run_info ~program ~options ~from_id:range.from_id
      ~to_id:range.to_id f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game ~info ~checkpoints:range.selected
       (run_plans ~save_end:f.save_after_pass ~runs_dir:f.runs_dir ~policy
          inputs plans))

(* The wire logs replayed so far were recorded before a passing end was saved
   in the game, so a replay makes no end save. *)
let replay_attempt ~save_end ~dir inputs checkpoint (backend : Wire.backend) =
  let log = Watch_report.log print_endline in
  let report = Sv_engine.Plan_watch.create checkpoint in
  let result =
    match
      Switch.Initial_screen.check ~log ~picture:backend.viewport
        (start_screen checkpoint)
    with
    | Error reason -> failed ~repeats:true ~at:"start" ~reason
    | Ok () -> run_checkpoint inputs ~save_end checkpoint ~log ~backend report
  in
  match result with
  | Ok () -> Ok 0
  | Error failure ->
      Daemon_run.save_failure ~log
        Run_record.{ dir; name = Filename.basename dir }
        ~save_states:false;
      log (failure.at ^ ": " ^ failure.reason);
      Ok 1

let replay_decls =
  Sv_actions.New_game_choices.decls
  @ [ Sv_actions.Game_choice.decl; Sv_actions.Starter_choice.decl ]

let replay ?(save_end = false) wirelog file args =
  let* pairs =
    Engine_expand.Table_decode.all_ok (List.map Run_options.pair args)
  in
  let* options = Run_options.check replay_decls pairs in
  let* plan = read_plan file in
  let* log = Replay.log_of_file wirelog in
  let* inputs = read_inputs ~options [ plan ] in
  Replay.check_with_backend log
    (replay_attempt ~save_end ~dir:(Filename.dirname wirelog) inputs
       plan.checkpoint)
