(** A fly's move of the map's cursor, closed on the map's own move: one stick
    pulse at a time, each move measured ({!Sv_readers.Map_shift}) and taken off
    what is left, until the cursor is within {!limits}[.arrive_px] of the place.

    Not in the fork: Programs/PokemonSV_WorldNavigation.cpp holds the stick for
    a time scaled from the distance; {!Sv_rules.Fly_route}'s pulses alone, open
    loop, ended 100 to 200 px off after 1000 px pans. *)

type game_steps = {
  read_window : unit -> Sv_readers.Gray_pgm.t option;
      (** {!Sv_readers.Map_shift.read} on a fresh frame of the map. *)
  press : Sv_rules.Fly_route.pulse -> release_ms:int -> unit;
      (** One stick pulse, released [release_ms] after. *)
  log : string -> unit;
}
(** What the move reads and does in the game. *)

type offset = { east : float; north : float }
(** A move on the map, px at default zoom. *)

type limits = {
  step_east_px : float;
      (** 120: a pulse's most east or west, so the next window still shows most
          of the last (375 px wide). *)
  step_north_px : float;
      (** 80: a pulse's most north or south (the window is 198 px high). *)
  arrive_px : float;  (** 10: this near the place, the move is done. *)
  steps : int;  (** 30 pulses at most. *)
  settle_ms : int;
      (** 500: the release after a pulse, for the map to settle before its
          window is read. *)
  between_ms : int;
      (** 250: the release between a route's open-loop pulses, so the next
          starts from rest. *)
  last_ms : int;  (** 800: after the last, for the map to settle. *)
  px_per_ms : float;
      (** 0.30: the cursor's speed at default zoom, the same from 100 ms to 3 s
          holds (console, 110 holds). *)
  quantum_px : float;
      (** 10: the cursor moves in steps of this (a game frame's), so a pulse is
          held for whole steps. *)
}
(** How far each pulse goes and when the move ends. *)

val limits : limits
(** The move's limits. *)

val step : offset -> offset
(** The next pulse's move for what is [left]: along the axis with more steps
    left, at most a step of it. *)

val pulse_of : offset -> Sv_rules.Fly_route.pulse
(** {!step}'s pulse: along its axis, held for its length in whole [quantum_px]
    at [px_per_ms], one quantum at least. *)

val press_route : game_steps -> Sv_rules.Fly_route.pulse list -> unit
(** A route's pulses open loop, released {!limits}[.between_ms] apart and
    [last_ms] after the last. *)

val run :
  game_steps ->
  start:Sv_readers.Gray_pgm.t ->
  east_px:float ->
  north_px:float ->
  offset
(** From [start], the window before the move, moves the cursor [east_px] east
    and [north_px] north: a pulse for {!step} of what is left, the window read
    (twice if it does not read) and the move measured against the last, taken as
    pressed when it cannot be; each pulse logged. Returns what is left at the
    end. *)

val move : game_steps -> Sv_rules.Fly_route.t -> unit
(** The route's move: {!run} from the window read first, or with none (no probe)
    the route's pulses open loop. *)
