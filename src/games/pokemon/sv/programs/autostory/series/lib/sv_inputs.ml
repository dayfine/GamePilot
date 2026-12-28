module New_game_event = Sv_autostory.New_game_event
module Live_new_game = Sv_autostory.Live_new_game
module Live_settings = Sv_autostory.Live_change_settings
module Live_map_tutorial = Sv_autostory.Live_map_tutorial

let ( let* ) = Result.bind

type t = {
  l_stick_png : string;
  options : Run_options.t;
  new_game : (Sv_actions.New_game_choices.t * Live_new_game.templates) list;
  settings : Live_settings.templates;
  map_tutorial : Live_map_tutorial.templates;
  overworld : Sv_walk_live.Live_overworld.templates;
  starter : Sv_actions.Starter_choice.t;
  game : Sv_actions.Game_choice.t;
  home_arts : (Sv_readers.Home_tile.game * string) list;
  place_maps : string -> Sv_walk_live.Point_map_files.t option;
  place_routes : (string * Sv_rules.Goal_route.t) list;
}

let read_prompt () =
  Repo_io.Repo_files.read_bytes Sv_readers.Left_stick_prompt.template_path

let new_game_templates ~game choices =
  Result.map
    (fun t -> (choices, t))
    (Live_new_game.read_templates ~game choices)

let uses_starter (p : Sv_engine.Plan.t) =
  List.exists
    (fun (e : Sv_engine.Plan.event) ->
      match (e.kind, e.way) with
      | Named_action _, Some ("pick_starter" | "league_interview") -> true
      | _ -> false)
    p.checkpoint.events

let refused_starter =
  "--options starter: no checkpoint in this run uses the starter \
   (01.03-pick-starter or 19.04-league-reception); an option that would do \
   nothing is refused, not ignored."

let language_key = "language"

let game_language options =
  Option.value ~default:Sv_actions.New_game_choices.default.language
    (Run_options.find options language_key)

let text_languages = [ "en"; "zh-Hant" ]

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

let run_wide =
  [ language_key; Sv_actions.Starter_choice.key; Sv_actions.Game_choice.key ]

let refused_new_game_options =
  "--options look and name are 00.00-new-game's choices, and this series has \
   no new game: start it at 00.00-new-game, or drop them (language is given to \
   every checkpoint, the game's text language, and game is the game every \
   checkpoint checks runs)"

let check_refused ~options ~choices plans =
  let new_game_keys =
    List.filter
      (fun (k, _) -> not (List.mem k run_wide))
      (Run_options.pairs options)
  in
  if choices = [] && new_game_keys <> [] then Error refused_new_game_options
  else if
    Sv_actions.Starter_choice.given options
    && not (List.exists uses_starter plans)
  then Error refused_starter
  else Ok ()

let read_places plans =
  let* held = Place_map_dir.read () in
  let maps = List.map (fun (m : Sv_walk_live.Point_map_files.t) -> m.id) held in
  let* routes = Place_routes.read ~maps plans in
  let* sets = Place_routes.sets routes plans in
  Ok (Place_map_dir.of_checkpoint ~sets held, routes)

let read ~options (plans : Sv_engine.Plan.t list) =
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
  let* overworld = Sv_walk_live.Live_overworld.read_templates ~language in
  let* home_arts = Running_game_check.read_arts () in
  let* place_maps, place_routes = read_places plans in
  Ok
    {
      l_stick_png;
      options;
      new_game;
      settings;
      map_tutorial;
      overworld;
      starter;
      game;
      home_arts;
      place_maps;
      place_routes;
    }
