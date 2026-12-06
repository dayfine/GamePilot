(** Sword and Shield, Turffield's Gym mission: the legs of one sweep of a pen. A
    Wooloo rolls ahead of the player, so walking north up a lane pushes what is
    in it toward the mat. A sweep finds the pen's south-west corner by its
    walls, then walks lanes west to east: north to the far wall (the mat's end
    of the pen), back south to the south wall, and a timed step east to the next
    lane. Every other sweep starts half a lane east, to cover the strips between
    the last sweep's lanes. New code, no fork counterpart. *)

(** What a leg is for. *)
type purpose =
  | South_wall  (** South to the pen's south wall. *)
  | West_wall  (** West to its west wall. *)
  | Half_lane  (** A half-lane step east, on an offset sweep. *)
  | Lane_north of int  (** Up lane [n] (from 0, west to east). *)
  | Lane_south of int  (** Back down lane [n] to the south wall. *)
  | Next_lane of int  (** East from lane [n] to lane [n + 1]. *)

(** How a leg ends. *)
type stop =
  | Wall  (** At a wall (a motion-flow stall), or after [hold_ms] at most. *)
  | Timed  (** After [hold_ms]. *)

type leg = {
  purpose : purpose;
  heading_deg : float;  (** Stick heading, clockwise from screen up. *)
  hold_ms : int;  (** The hold, or a wall leg's longest. *)
  stop : stop;
}
(** One stick hold of a sweep. *)

val wall_ms : int
(** The longest a wall leg holds before it counts as there: 8 s, as the plans'
    walks to a wall. *)

val offset : sweep:int -> bool
(** Whether sweep [n] (from 1) starts half a lane east: the even ones. *)

val legs : lanes:int -> lane_ms:int -> offset:bool -> leg list
(** The legs of one sweep, in order. *)

val purpose_name : purpose -> string
(** ["south wall"], ["lane 2 north"] and the like, lanes counted from 1. *)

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
