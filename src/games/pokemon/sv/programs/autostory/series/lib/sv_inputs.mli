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
  overworld : Sv_autostory.Live_overworld.templates;
      (** Templates for overworld walks and menus. *)
  starter : Sv_actions.Starter_choice.t;  (** Starter choice for the run. *)
  game : Sv_actions.Game_choice.t;
      (** The run's game: 00.00-new-game launches it, and a first attempt of any
          other checkpoint checks that it runs. *)
  wild_battle : Sv_actions.Walk_wild_battle_choice.t;
      (** The run's [wild] option: fight or flee a wild battle in a walk. *)
  home_titles : (Sv_readers.Home_tile.game * string) list;
      (** Both games' HOME title PNG bytes, to tell which one runs. *)
}
(** Templates and choices read before claiming the console. *)

val read : options:Run_options.t -> Sv_engine.Plan.t list -> (t, string) result
(** Validates [options] against [plans] and loads every required template PNG.
*)
