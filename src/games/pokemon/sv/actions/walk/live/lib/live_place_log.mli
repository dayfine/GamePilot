(** Where the player is, read in point maps beside a checkpoint's dodging walks
    and only logged ({!Sv_place.Place_log}): no stick depends on it. The first
    walk is taken to start where the maps' axes do. GamePilot's own.

    {!Live_dodge_race} calls {!choose_maps}, {!sent}, {!saw} on each frame and
    {!race_ended}, in this order, for each batch of sticks. A batch keeps its
    maps, so one that runs further than they reach reads nothing at its end. *)

type t
(** A checkpoint's log, its probe held. *)

val holding :
  picture:Wire.box ->
  log:(string -> unit) ->
  Point_map_files.t option ->
  (t option -> 'a) ->
  'a
(** Uploads the maps and holds one probe, ["place"], while the function runs;
    only what it is given changes that probe's maps, so they change only while
    it is held. With no maps nothing is sent. Maps the probe cannot take are
    logged, and the function runs without. *)

val choose_maps : t -> unit
(** Gives the probe the maps nearest to where the player should be now, when
    they are others than it has. *)

val sent : Wire.command list -> t_ms:float -> t -> unit
(** These sticks go out at this daemon time. *)

val saw : Effects.measurements -> in_battle:bool -> t -> unit
(** Keeps the frame's place, if it is new. Performs no effect. *)

val race_ended : stopped_at:float option -> t -> unit
(** Logs the places kept, a line each, and "no maps here" once where the ground
    has none. [stopped_at] is when the sticks were let go, [None] when they ran
    out. A battle moves the player, so after one the log goes on from
    {!Sv_place.Flee_landing.counted}. *)
