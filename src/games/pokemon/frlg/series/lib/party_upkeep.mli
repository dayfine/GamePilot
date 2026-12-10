(** The console's kept party ({!Party_cache}) in use: a pre-flight's party read
    that takes the kept members and reads only the rest, and the series' upkeep
    after each pass and at its end. On the Switch only: mGBA starts from save
    states, where a read is cheap. GamePilot's own. *)

val read :
  log:(string -> unit) ->
  run:string ->
  use_kept:bool ->
  Census_cache.save option ->
  Room_policy.member list option
(** In the effect context, from the overworld: the party, its kept members taken
    as read when [use_kept] and the party menu's count allow, then kept as of
    run [run]. With no save (mGBA), every member read and nothing kept. [None]
    when the read failed. *)

val held : Live_checkpoint.setup -> Party_cache.t option
(** The console save's kept party while fresh: read it before a pass is marked
    ({!Census_cache.mark_pass}). [None] on mGBA. *)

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
