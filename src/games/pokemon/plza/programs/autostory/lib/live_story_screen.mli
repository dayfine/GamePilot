(** The story screen read live, each read turned into a {!Plza_story.Look.t} as
    PokemonLZA_AutoStoryConsoleBackend.cpp fills its look: the HOME menu
    ({!Switch.Home_screen}) first, else {!Plza_readers.Story_screen}, Confirm
    Choices and whether the frame repeats the last read. Its probes also serve
    the reload ({!Game_reload}). A read waits for a frame newer than the inputs
    before it ({!Switch.Fresh_frame}). *)

val probes :
  picture:Wire.box -> assets:Plza_readers.Blob_assets.t -> Wire.probe_spec list
(** Every probe a read needs; subscribe them around the run. *)

val game_steps :
  picture:Wire.box ->
  log:(string -> unit) ->
  log_detail:(string -> unit) ->
  Plza_story.Steps.game_steps
(** The story actions' steps on the live game: inputs through {!Effects.submit},
    reads as above. *)
