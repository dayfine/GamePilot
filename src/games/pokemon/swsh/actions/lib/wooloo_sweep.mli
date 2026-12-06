(** Sword and Shield, Turffield's Gym mission: the legs of one sweep of a pen. A
    Wooloo rolls ahead of the player, so walking north up a lane pushes what is
    in it toward the mat. New code, no fork counterpart.

    The herd starts on the pen's south edge (the plan's walk puts the player
    there), its start row: a pen that opens south into the last one has no south
    wall, and a walk south would run back into the last pen. A sweep goes west
    to the wall, then walks lanes west to east: north until a wall (the far end,
    or a hedge), back south for as long as that took, and a timed step east to
    the next lane. Every other sweep starts half a lane east, to cover the
    strips between the last sweep's lanes. A sweep after the first finds the
    start row again by its west wall: north to the wall there, then south for as
    long as the first sweep's first lane took to go north.

    A pen closed to the south ([south_wall]) is swept from its south wall
    instead: south and west to the corner, and each lane back down to the wall.
*)

(** What a leg is for. *)
type purpose =
  | South_wall  (** South to the pen's south wall. *)
  | West_wall  (** West to its west wall. *)
  | Anchor_north  (** North by the west wall, to find the start row again. *)
  | Start_row  (** South from there, back to the start row. *)
  | Half_lane  (** A half-lane step east, on an offset sweep. *)
  | Lane_north of int  (** Up lane [n] (from 0, west to east). *)
  | Lane_south of int  (** Back down lane [n]. *)
  | Next_lane of int  (** East from lane [n] to lane [n + 1]. *)

(** How a leg ends. *)
type stop =
  | Wall  (** At a wall (a motion-flow stall), or after [hold_ms] at most. *)
  | Timed  (** After [hold_ms]. *)
  | Mirror
      (** After as long as the wall leg before it walked: back to where that leg
          started. *)

type leg = {
  purpose : purpose;
  heading_deg : float;  (** Stick heading, clockwise from screen up. *)
  hold_ms : int;  (** The hold, a wall leg's longest, or a mirror's longest. *)
  stop : stop;
}
(** One stick hold of a sweep. *)

val wall_ms : int
(** The longest a wall leg holds before it counts as there: 8 s, as the plans'
    walks to a wall. *)

val offset : sweep:int -> bool
(** Whether sweep [n] (from 1) starts half a lane east: the even ones. *)

val legs :
  south_wall:bool ->
  start_row_ms:int option ->
  lanes:int ->
  lane_ms:int ->
  offset:bool ->
  leg list
(** The legs of one sweep, in order. [start_row_ms] is how far south of the wall
    the start row is by the west wall, for a sweep after the first; with [None]
    (the first sweep) the player is on the start row already. *)

val back_ms : walked_ms:float -> int
(** How long to walk back over a wall leg that took [walked_ms]: that, less the
    300 ms the player stands at the wall before the motion-flow stall calls it
    one, so the way back stops short rather than past where it started. *)

val at_start_row : purpose -> bool
(** Whether this leg ends on the start row before the lanes, where a sweep after
    the first looks for Wooloo: {!South_wall} or {!Start_row}. *)

val purpose_name : purpose -> string
(** ["west wall"], ["lane 2 north"] and the like, lanes counted from 1. *)

type tally = {
  number : int;  (** The sweep's number, from 1. *)
  started_ms : float;  (** When it started. *)
  first_wool : int option;  (** Wool in view at its first lane's start. *)
  last_wool : int;  (** Wool in view at its last lane's end so far. *)
  lane_started_ms : float;  (** When the current lane started. *)
  lane_wool : int;  (** Wool in view at the current lane's start. *)
}
(** One sweep's record, for its lane and sweep lines. *)

val start_tally : number:int -> now:float -> tally
(** Sweep [number] starts at [now]. *)

val name : tally -> string
(** ["sweep 2 (half a lane east)"]. *)

val lane_started : tally -> now:float -> wool:int -> tally
(** A lane starts with this much wool in view. *)

val lane_ended : tally -> now:float -> lane:int -> wool:int -> tally * string
(** Lane [lane] (from 0) ends with this much wool in view, and its log line: its
    time and the wool at its start and end. *)

val sweep_line : tally -> now:float -> string
(** The sweep's log line: its time and the wool at its start and end. *)

val leg_line : tally -> leg -> hold_ms:int -> took_ms:float -> string
(** A leg's log line: what it was for, its heading, the hold asked (a wall leg's
    longest, a mirror's measured way back) and how long it took. *)
