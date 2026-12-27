(** Scores for a console's timing offset over its misses: each miss names every
    offset it could imply (one per matched state); the offset most misses agree
    on, within ±1 frame and ±2 advances of jitter, scores highest. GamePilot's
    own, deliberately unlike the fork's [update_history]
    (PokemonFRLG_RngCalibration.cpp), which votes and commits one state: here
    every candidate stays, so a chance early agreement loses to the true offset.
    The kernel: each candidate supports the offsets within that jitter; a weak
    prior keeps the origin ahead until misses agree elsewhere. *)

type cell = {
  frames : int;  (** Boot offset, in frames, from the origin. *)
  advances : int;  (** In-game offset, in advances, from the origin. *)
}
(** An offset relative to the origin (the calibration the hunt started from). *)

type params = {
  frame_radius : int;
      (** How far, in frames, a candidate supports its neighbours (1). *)
  advance_radius : int;
      (** How far, in advances, a candidate supports its neighbours (2). *)
  edge_frame_weight : float;
      (** The weight of a neighbour a frame away, against 1 for the same frame
          (0.5). *)
  prior_weight : float;  (** The prior's score at the origin (0.5). *)
  prior_sigma_frames : float;  (** The prior's spread in frames (10). *)
  prior_sigma_advances : float;  (** The prior's spread in advances (500). *)
}
(** The kernel a candidate spreads over nearby offsets, and the weak prior that
    the origin is right. *)

val default_params : params
(** The defaults: kernel ±1 frame (half weight off the frame) and ±2 advances
    (falling linearly, 1, 2/3, 1/3), prior 0.5 at the origin with spreads of 10
    frames and 500 advances. *)

type t
(** The misses so far, each its candidate offsets. *)

val empty : t
(** No miss. *)

val add : t -> cell list -> t
(** [t] with one more miss, whose candidates are the given offsets; an empty
    list (the search matched nothing), or the same several candidates as an
    earlier miss (the same reading at the same aim), leaves [t] unchanged. A
    lone candidate counts every time. *)

val misses : t -> cell list list
(** Each miss's candidates, oldest miss first. *)

val implied : aimed:cell -> frames_late:int -> advances_late:int -> cell
(** The offset a candidate implies: an attempt aimed with [aimed] landed
    [frames_late] seed rows and [advances_late] advances after its target, so
    the console needs the offset moved back by as much. *)

val kernel : ?params:params -> cell -> cell -> float
(** The support a candidate gives an offset: 1 at the candidate, falling
    linearly along advances to [1 / (advance_radius + 1)] at the radius,
    [edge_frame_weight] times that a frame off, 0 beyond the radii. *)

val score : ?params:params -> t -> cell -> float
(** The prior plus, for each miss, its best candidate's kernel at the offset. *)

val best : ?params:params -> t -> cell
(** The highest-scoring offset (the origin when [t] is {!empty}); a tie goes to
    the lowest frames, then the lowest advances. Time and memory are linear in
    the candidates (each reaches 15 offsets). *)

val agreed_advances : ?params:params -> t -> int option
(** The in-game offset the misses agree on whatever their frames: at least three
    different misses name one within the advance radius, and each they name out
    of its reach has a whole miss less; a tie goes nearest the origin. [None]
    until then. Misses that name the same advances count once. *)
