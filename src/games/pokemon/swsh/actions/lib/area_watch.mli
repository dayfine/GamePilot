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

val arrives : Swsh_rules.walk -> Walk_monitor.motion_frame -> bool
(** Whether [frame]'s banner names the area a walk with [stop_on_area] ends at.
*)

val arrived : Engine_run.Failure.cause
(** What a hold that {!arrives} returns, to skip the walk's remaining legs;
    {!guard} turns it into success. *)

val out_of_legs : Swsh_rules.walk -> (unit, Engine_run.Failure.cause) result
(** A resumed walk with no legs left: [no_area_banner] for one that ends at an
    area it has not seen, else done. *)

val guard :
  'outcome race ->
  watch_banner:watch_banner ->
  Swsh_rules.walk ->
  ('outcome race -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result * Swsh_rules.walk
(** Runs [walk_legs] noting each frame's banner area, and fails with
    [wrong_area] or [no_area_banner] unless [walk]'s area showed (a late banner
    gets a few seconds, except with [stop_on_area], whose hold ends on the
    banner). Returns the walk to resume, unchecked once the area showed. *)
