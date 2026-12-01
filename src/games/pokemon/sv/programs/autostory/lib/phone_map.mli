(** The Rotom Phone's map from the overworld, as the fork's
    PokemonSV_MenuNavigation.cpp opens and leaves it: the map opened and put in
    its fixed view ([open_map_from_overworld]), the phone left back to the
    overworld ([leave_phone_to_overworld]), and a new destination marker set on
    it (PokemonSV_AutoStoryTools.cpp's [realign_player] with
    [REALIGN_NEW_MARKER]), which turns the player toward the marker once the
    phone is closed.

    Where it differs: as 01.02-map-tutorial's (where these steps came from),
    opening presses A on a tutorial page and the right stick's click on the
    rotating map until the fixed view shows ({!Sv_readers.Map_screen}), each map
    read acted on only once it holds 2 s; the fork presses both on any rotating
    map, which it cannot tell from the tutorial. The fork's battle watchers (an
    unexpected wild battle) are not ported: no battle reader yet. *)

type screen = {
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  white_a : bool;  (** {!Sv_readers.White_a_button.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
}
(** What the map steps read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Story_input.submit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
      (** A line for the run's log, the checkpoint's prefix added. *)
}
(** What the map steps read and do in the game. *)

val open_map : game_steps -> (unit, Engine_run.Failure.cause) result
(** The overworld within 10 s ([map_failed] without), Y, then until the fixed
    view holds (2 min at most, else [map_failed]): A on a tutorial page, the
    right stick's click on the rotating view, Y on the overworld, B at a
    dialog's advance arrow, A at a prompt or the white A button. *)

val leave_phone : game_steps -> (unit, Engine_run.Failure.cause) result
(** Y every 8 s, at most 10, until the overworld; [map_failed] after the tenth.
*)

type marker = {
  x : float;  (** The left stick's tilt moving the map's cursor, -1 to 1. *)
  y : float;  (** Its vertical part, +y up (north). *)
  cursor_ms : int;  (** How long it is held. *)
}
(** Where a new marker goes: the cursor moved from the player on the map in its
    fixed view (north up). *)

val set_marker : game_steps -> marker -> (unit, Engine_run.Failure.cause) result
(** {!open_map}, ZR (zoom), the tilt held then 1 s centred, A twice (the place,
    then setting the marker), {!leave_phone}; each press 160 ms, 840 ms after.
*)
