(** 00.00-new-game's new game ({!Plza_story.New_game_intro}) on the live
    console: its screen read in the effect context, the HOME menu
    ({!Switch.Home_screen}), the intro's screens
    ({!Plza_readers.Intro_screens}), the name keyboard's cursor and text field
    ({!Switch.Keyboard_typing}) and Confirm Choices
    ({!Plza_readers.Confirm_choices}), each read on a frame newer than the
    inputs sent before it ({!Switch.Fresh_frame}).

    The launch is the fork's (PokemonLZA_AutoStoryLaunch.cpp), as
    {!Switch.Launch_by_title} does it with PLZA's title
    ({!Plza_readers.Switch_home_tile}). *)

val probes :
  picture:Wire.box -> home_title:Effects.template_hash -> Wire.probe_spec list
(** The probes a read needs, subscribed only while 00.00-new-game runs, with
    PLZA's HOME title template ({!Plza_readers.Switch_home_tile.title_template})
    uploaded. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  home_title:Effects.template_hash ->
  Plza_story.New_game_choices.t ->
  Plza_story.Steps.outcome
(** The new game, with {!probes} subscribed around it. *)
