(** Pushing a round thing across a screen whose camera follows the player: the
    next stick move that brings the player behind the target, as seen along a
    goal heading, and then pushes it that way. Headings are degrees clockwise
    from screen up. "Behind" is the side opposite the goal heading. *)

type target = { centre : Screen_point.t; radius : float }
(** What is pushed: a disc on screen. *)

(** What a move does. *)
type kind =
  | Approach  (** Toward the spot behind the target, from afar ({!approach}). *)
  | Sidestep  (** Out of the target's way, before getting behind it. *)
  | Behind  (** Back, away from the goal, until behind the target. *)
  | Align  (** Sideways into line with the target. *)
  | Push  (** Behind and in line: run into it along the goal heading. *)

val kind_name : kind -> string
(** ["approach"], ["sidestep"], ["behind"], ["align"] or ["push"]. *)

type move = { kind : kind; heading_deg : float; hold_ms : int; settle_ms : int }
(** One stick hold, then a wait before the next look. *)

(** Which way a {!Sidestep} goes. *)
type sidestep_to =
  | Away  (** Away from the target, to the right of the goal when level. *)
  | Heading of float  (** Always this heading. *)

(** How an {!Approach} goes. *)
type approach =
  | Straight  (** Straight at the spot behind, before lining up. *)
  | In_line
      (** Line up first, then along the goal heading while more than [far_px]
          short of the spot behind. *)

type t = {
  clearance_px : float;  (** How far behind the target's edge to push from. *)
  sidestep_back_px : float;
      (** Within the target's radius plus this behind it (or in front), the
          player may be in its way. *)
  sidestep_side_px : float;
      (** ... and within its radius plus this to the side: sidestep. *)
  approach_inclusive : bool;
      (** Whether exactly [sidestep_back_px] behind counts as clear for an
          {!Approach}. *)
  behind_slack_px : float;  (** Close enough to the spot behind. *)
  aligned_px : float;  (** Close enough in line to push. *)
  far_px : float;  (** Beyond this from the spot behind, {!Approach} it. *)
  ms_per_px : float;  (** Stick ms per pixel of distance. *)
  shortest_ms : int;  (** The shortest hold sized by distance. *)
  longest_ms : int;  (** The longest hold sized by distance. *)
  sidestep_ms : int;  (** How long a {!Sidestep} holds. *)
  push_ms : int;  (** How long a {!Push} holds. *)
  settle_ms : int;  (** The wait after any move but a push. *)
  push_settle_ms : int;  (** The wait after a push. *)
  sidestep_to : sidestep_to;  (** Which way a {!Sidestep} goes. *)
  approach : approach;  (** How an {!Approach} goes. *)
}
(** How a push is planned. Distances are in the frame's units: pixels, or
    fractions of the frame for a normalised reader. *)

val hold_for : t -> float -> int
(** The hold for a distance in the frame's units, clamped. *)

val next : t -> heading_deg:float -> player:Screen_point.t -> target -> move
(** The next move to push the target along the heading. *)
