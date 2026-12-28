(** Where the player is, read in point maps beside a checkpoint's dodging walks
    and only logged ({!Sv_place.Place_log}): no stick depends on it. The first
    walk is taken to start where the maps' axes do. GamePilot's own. *)

val holding :
  delays:Sv_motion.Loop_delays.t ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Point_map_files.t option ->
  (Sv_dodging.Frame_listener.t list -> 'a) ->
  'a
(** Uploads the maps and holds one probe, ["place"], while the function runs,
    given what hears of each race: a line is logged for each place. A battle
    moves the player to {!Sv_place.Flee_landing.counted}. With no maps, or maps
    the probe cannot take, nothing hears of the races. *)
