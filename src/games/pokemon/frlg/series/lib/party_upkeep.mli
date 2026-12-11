(** The console's kept party ({!Party_cache}) and party menu look
    ({!Party_look}) in use: a pre-flight's party read that takes the kept
    members and reads only the rest, or takes every member when the party menu
    looks as at the last full read, and the series' upkeep before each run,
    after each pass and at its end. On the Switch only: mGBA starts from save
    states, where a read is cheap. GamePilot's own. *)

val read :
  log:(string -> unit) ->
  run:string ->
  use_kept:bool ->
  Census_cache.save option ->
  Room_policy.member list option
(** From the overworld: the party, kept as of run [run]. With [use_kept], kept
    members are taken as the menu's count allows, or all of them when the menu
    looks as at the last full read ({!Party_look}). mGBA (no save) reads every
    member and keeps nothing. [None] when the read failed. *)

val before_run : Live_checkpoint.setup -> Live_checkpoint.checkpoint -> unit
(** Before a run of the checkpoint on the console: drops the kept look when its
    plan may change moves the party menu does not show
    ({!Frlg_checkpoints.Party_effects.move_changes_show}), passed or not. *)

val held : Live_checkpoint.setup -> Party_cache.t option
(** The console save's kept party while fresh: read it before a pass is marked
    ({!Census_cache.mark_pass}). [None] on mGBA. *)

val at_start :
  Live_checkpoint.setup -> Live_checkpoint.checkpoint -> Room_policy.member list
(** The party's first members, with their moves, at the start of a run of the
    checkpoint from the console's save: the {!held} ones. [[]] for a run from a
    later event, for a repeating checkpoint (a round starts from the last
    round's end, which no pass has kept), on mGBA, or when none is held. *)

val after_pass :
  Live_checkpoint.setup ->
  Live_checkpoint.checkpoint ->
  Run_record.t list ->
  Party_cache.t option ->
  unit
(** After the checkpoint passed in these runs' folders, each pass saved in the
    game, and the pass marked: [held] carried through its plan once per pass and
    kept again; the kept party dropped when a pass was not saved, the run was
    partial, or nothing was held. *)

val forget : Live_checkpoint.setup -> unit
(** Drops the console save's kept party: a run failed, stopped or repeated. *)
