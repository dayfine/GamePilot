(** Pre-run template and option validation for SV AutoStory checkpoints: reads
    every template PNG and checks [--options] before the console is claimed. *)

type t = {
  l_stick_png : string;  (** Left-stick prompt template PNG bytes. *)
  options : Run_options.t;  (** Validated [--options] for the run. *)
  new_game :
    (Sv_actions.New_game_choices.t * Sv_autostory.Live_new_game.templates) list;
      (** Per-choice templates for [00.00-new-game] checkpoints. *)
  settings : Sv_autostory.Live_change_settings.templates;
      (** Templates for [change_settings]. *)
  map_tutorial : Sv_autostory.Live_map_tutorial.templates;
      (** Templates for [map_tutorial]. *)
  overworld : Sv_walk_live.Live_overworld.templates;
      (** Templates for overworld walks and menus. *)
  starter : Sv_actions.Starter_choice.t;  (** Starter choice for the run. *)
  game : Sv_actions.Game_choice.t;
      (** The run's game: 00.00-new-game launches it, and a first attempt of any
          other checkpoint checks that it runs. *)
  home_arts : (Sv_readers.Home_tile.game * string) list;
      (** Both games' HOME tile art PNG bytes, to tell which one runs. *)
  place_maps : Sv_walk_live.Point_map_files.t option;
      (** Maps to read a dodging walk's places in ({!Place_map_dir}). *)
  place_routes : (string * Sv_rules.Goal_route.t) list;
      (** The routes walked by those places ({!Place_routes}). *)
}
(** Templates and choices read before claiming the console. *)

val read : options:Run_options.t -> Sv_engine.Plan.t list -> (t, string) result
(** Validates [options] against [plans] and loads every required template PNG.
*)
