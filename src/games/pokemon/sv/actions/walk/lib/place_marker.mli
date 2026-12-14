(** A plan's [place_marker]: a map marker put at an offset from a flypoint's
    icon, ported from Programs/PokemonSV_WorldNavigation.cpp's
    [place_marker_offset_from_flypoint] and
    [move_cursor_to_position_offset_from_flypoint]. The map opens, zooms, the
    stick nudges the cursor near the icon, then pushes until the nearest icon
    sits at the spot's [at], so the cursor at the frame's centre is the marker's
    place; A, A places it. Where it differs: the readers give icon centres,
    taken back to the fork's top lefts by {!icon_half_size}. *)

type cursor_push = {
  stick : float * float;  (** The left stick's tilt, [y] up. *)
  hold_ms : int;  (** How long it is held. *)
  settle_ms : int;  (** The wait after it, its 240 ms release included. *)
}
(** One push of the map's cursor toward the spot. *)

val frame_width : float
(** 1920: the frame's width, px. *)

val frame_height : float
(** 1080: the frame's height, px. *)

val icon_half_size : Sv_rules.Fly_route.flypoint -> float * float
(** Half an icon's red or blue blob, px: (18, 18) for a Center's, (11.5, 10.5)
    for a fast-travel one (the templates' sizes). *)

val icon_corner :
  Sv_rules.Fly_route.flypoint ->
  Sv_readers.Map_pokecenter_icons.icon ->
  float * float
(** An icon read's top left, fractions of the frame. *)

val nearest : at:float * float -> (float * float) list -> (float * float) option
(** The icon corner nearest [at] (frame px apart); [None] with none. *)

val push_toward :
  at:float * float -> attempt:int -> float * float -> cursor_push option
(** The fork's push for an icon corner read on attempt [attempt] (from 0): half
    tilt toward the icon over its distance, a quarter of that and a shorter hold
    within 31.6 px, half again within 2.2 px, held 8 ms per tick
    ([distance * 0.29] or [* 0.1] ticks, 3 at least), 500 ms more when over 10
    px after attempt 4; [None] once within 1.01 px. *)

val cursor_attempts : int
(** 20: the fork's pushes at most; the marker is placed after them anyway. *)

val retry_limit_ms : int
(** 120000: how long the event tries again after a failure (the fork's 2
    minutes). *)

val run :
  Overworld_menu.game_steps ->
  Sv_rules.Action.marker_spot ->
  (unit, Engine_run.Failure.cause) result
(** From the overworld: Y, the spot's zoom (ZR or ZL, 160 ms, 840 ms after), its
    nudge (then 1 s), the pushes, A, A, and B back to the overworld. With no
    icon of the spot's kind on the map, back to the overworld and again;
    [marker_failed] after {!retry_limit_ms}. *)
