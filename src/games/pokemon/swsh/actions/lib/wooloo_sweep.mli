(** Sword and Shield, Turffield's Gym mission: where a sweep of a pen walks, in
    short steps with a look after each. Walking north up a lane pushes the wool
    in it toward the mat. A sweep goes back to the start row (the pen's south
    edge), to the corner's wall (west, or east for an east side), then walks
    lanes away from it: to the lane's column, north to the far wall, back to the
    start row. Where the player is comes from how long each hold moved
    ({!position}). New code, no fork counterpart. *)

type position = {
  east_ms : float;
      (** East of the corner's wall: the west wall, or with the east side the
          east wall (and negative west of it). *)
  north_ms : float;  (** North of the start row. *)
  walled : bool;  (** The corner's wall has been reached: [east_ms] counts. *)
}
(** Where the player is, in ms of stick. *)

val origin : position
(** Where the herd starts: row 0, the wall not yet reached. *)

val moved : position -> heading_deg:float -> moved_ms:float -> position
(** After a hold toward a heading (clockwise from north; a slant moves both
    ways) that moved for [moved_ms]. *)

(** What a goal walks to. *)
type kind =
  | West_wall  (** West until a wall. *)
  | East_wall  (** East until a wall: the corner of the east side. *)
  | Start_row
      (** South to the start row: until the last pen's mat shows below the
          player, and never further south than the herd has gone north. *)
  | Column  (** East or west to the lane's column. *)
  | Far_wall  (** North until a wall: the far end or a hedge. *)

type goal = {
  kind : kind;
  lane : int option;  (** From 0, away from the corner's wall. *)
}
(** One goal of a sweep. *)

type t = {
  number : int;  (** The sweep's number, from 1. *)
  side : Swsh_rules.side option;  (** The half the sweep keeps to. *)
  lane_ms : int;  (** Stick ms between lanes. *)
  band_ms : float;
      (** How far from the corner's wall the lanes reach: [lanes] lanes. *)
  goals : goal list;  (** What is left, the current goal first. *)
  position : position;
  stalls : int;  (** Steps in a row on the current goal that did not move. *)
  goal_steps : int;  (** Steps on the current goal. *)
}
(** A sweep under way. *)

val start :
  number:int ->
  side:Swsh_rules.side option ->
  lanes:int ->
  lane_ms:int ->
  position ->
  t
(** Sweep [number] from where the player is. With [East] its corner is the east
    wall and its lanes go west from it; otherwise the west wall, lanes east. *)

val from_wall_ms : t -> float
(** How far the player is from the corner's wall, toward the pen's middle. *)

val settle : t -> mat_behind:bool -> t
(** Drop the goals the position has reached; [mat_behind] (the last pen's mat in
    view south of the player) reaches the start row, which becomes the
    position's row 0. *)

type step = { heading_deg : float; hold_ms : int }
(** One short hold. *)

val next_step : t -> step_ms:int -> step option
(** The current goal's next hold, at most [step_ms] (less to stop on a row or
    column); [None] when the sweep is done. Call after {!settle}. *)

val after_step : t -> step -> moved_ms:float -> stalled:bool -> t * goal option
(** Count a sweep step that moved for [moved_ms] (and whether it stalled), and
    the goal it ended, if it did: after 2 steps in a row that did not move, or
    20 steps on a lane's goal (60 on the corner's). *)

val chased : t -> heading_deg:float -> moved_ms:float -> t
(** A chase hold moved the player: only the position changes. *)

val step_text : step -> goal option -> string
(** A sweep step for the log: ["walk 0 deg 500 ms, lane 1 far wall reached"]. *)

val goal_name : goal -> string
(** ["west wall"], ["lane 2 far wall"] and the like, lanes counted from 1. *)

val describe : t -> string
(** ["sweep 1, lane 2 far wall, 1.2 s E 3.4 s N"]: the sweep (with its side,
    ["sweep 1 (west side)"], when it keeps to one), its current goal and the
    position. *)

val sweep_line : t -> ms:float -> wool:int * int -> string
(** A sweep's log line, the same for the whole sweep. *)
