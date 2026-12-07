(** A walk's check of Sword and Shield's area-name banner: the last area a
    settled banner named while the walk ran, against the walk's [area]. *)

type 'outcome race =
  Wire.command ->
  stop:(Walk_monitor.motion_frame -> bool) ->
  until_screen:bool ->
  'outcome
(** A walk's raced command, as in its [game_steps]. *)

type watch_banner =
  (unit -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** Runs a walk with the area banner read on every frame. *)

val guard :
  'outcome race ->
  watch_banner:watch_banner ->
  Swsh_rules.walk ->
  ('outcome race -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result * Swsh_rules.walk
(** Runs [walk_legs] noting each frame's banner area, and fails with
    [wrong_area] or [no_area_banner] unless [walk]'s area showed (a late banner
    gets a few seconds). Also returns the walk to resume, unchecked once the
    area showed. A walk with no area just runs. *)
