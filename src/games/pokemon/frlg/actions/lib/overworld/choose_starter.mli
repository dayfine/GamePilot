(** Oak's Lab starter selection action ([choose_starter]): walks to the chosen
    starter's Poké Ball ([step = "approach"]) or takes the ball, declines a
    nickname, watches the rival pick his ball, and steps south off row 5 to
    clear the rival ([step = "pick"]), or only steps south once Gift RNG has
    taken the ball and the rival his ([step = "clear"]). Reads
    [--options starter], defaulting to [squirtle]. *)

val lab_map : string
(** ["PalletTown_ProfessorOaksLab"]. *)

val ball_tile : Frlg_battle.Rival_teams.starter -> Grid_geometry.Tile_pos.t
(** Tile south of the starter's ball on Oak's table: Bulbasaur [(8, 5)],
    Squirtle [(9, 5)], Charmander [(10, 5)]. *)

val starter_from_options :
  Run_options.t -> (Frlg_battle.Rival_teams.starter, string) result
(** Reads [starter] from [options], defaulting to [Squirtle] when unset. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Handles [choose_starter] with [args.step = "approach" | "pick" | "clear"].
*)
