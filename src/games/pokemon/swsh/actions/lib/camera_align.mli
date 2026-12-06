(** Turn a free camera until a far landmark sits where the next leg needs it:
    the closed-loop step before a leg too narrow for an open-loop camera turn,
    whose hold lands the camera one of two frames apart from run to run (02.01's
    door, 2026-12-05). *)

type game_steps = {
  read_left_px : unit -> int option;
      (** The landmark's left edge on a fresh frame, 1920-wide pixels, or [None]
          when it is not on screen. *)
  turn : x:float -> hold_ms:int -> unit;
      (** Hold the right stick at [x] for [hold_ms], then let the camera settle.
      *)
  log : string -> unit;
}
(** What aiming reads and does in the game: the landmark's place on a fresh
    frame, and a right-stick hold. *)

val align :
  game_steps ->
  target_x:int ->
  tolerance_px:int ->
  (unit, Engine_run.Failure.cause) result
(** Tap the camera toward [target_x] until the landmark is within [tolerance_px]
    of it, at most 10 taps. Fails when the landmark is not seen or does not
    settle. *)

val tap_ms : int -> int
(** The hold for an offset of that many pixels: about 2.4 px per ms of full
    tilt, a little under, between 30 and 250 ms. *)
