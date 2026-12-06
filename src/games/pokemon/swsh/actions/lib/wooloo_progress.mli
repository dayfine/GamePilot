(** Sword and Shield, Turffield's Gym mission: what the herd has done so far,
    for its stall checks and its blacklist. New code, no fork counterpart.

    {b Progress.} A look makes progress when the target of the last push is no
    longer at its spot (it rolled away), or fewer wool blobs are in view than on
    any look before that showed some. Screen rows do not say which part of the
    pen a sheep is in (the camera moves) and the reader does not tell the mat
    apart, so these are what a frame can say.

    {b Blacklist.} The camera follows the player, so a target at the same spot
    on screen step after step has not moved relative to the player: the bucket
    at the south wall, the count board. After 4 such steps its spot is ignored
    for 15 steps.

    {b Wool seen.} A sweep counts the steps it chased wool, less those spent on
    a target it then blacklisted: a sweep that chased nothing else found the pen
    empty. *)

type spot = {
  at : Wooloo_push.point;  (** Where it was on screen. *)
  until_step : int;  (** The step from which it counts again. *)
}
(** A blacklisted spot. *)

type t = {
  since_progress : int;  (** Looks since the last progress. *)
  sweeps_since_progress : int;  (** Sweeps started since the last progress. *)
  fewest_wool : int option;
      (** The fewest wool blobs on a look that showed some. *)
  pushed : Wooloo_push.point option;
      (** The spot the last step pushed at, until the next look. *)
  last_target : Wooloo_push.point option;  (** The last step's target. *)
  still : int;  (** Steps in a row the target has stayed at its spot. *)
  avoided : spot list;  (** Blacklisted spots. *)
  seen : int;  (** This sweep's steps that chased wool not since blacklisted. *)
  on_target : int;  (** Steps on the current target. *)
}
(** The herd's record. *)

val start : t
(** Nothing seen yet. *)

val note_look : t -> Swsh_readers.Wooloo_flock.blob list -> t
(** Count a look's wool: progress resets both counts, otherwise [since_progress]
    goes up by one. *)

val sweep_started : t -> t
(** A sweep begins: one more sweep without progress, nothing seen yet, and the
    target is forgotten. *)

val chase_started : t -> t
(** The chase starts (again) after a sweep: its count of looks without progress
    starts over. *)

val lost_sight : t -> t
(** No target this step. *)

val sighting : t -> Wooloo_push.point -> t
(** The step's target is here: [still] goes up if it is where the last one was
    (within 40 px), else back to 0. *)

val chasing : t -> t
(** This step chases the target {!sighting} saw: counted as wool seen. *)

val saw_wool : t -> t
(** This sweep step saw wool in the pen without chasing it (it is in the lane
    ahead, or the chase is off for now): counted as wool seen. *)

val stuck : t -> bool
(** The target has stayed at its spot for 4 steps. *)

val avoid : t -> step:int -> Wooloo_push.point -> t
(** Blacklist this spot from [step] for 15 steps, take the steps spent on it off
    the wool seen, and forget the target. *)

val blacklist_steps : int
(** How many steps a spot stays blacklisted. *)

val expire : t -> step:int -> t
(** Drop the spots whose time is up at [step]. *)

val avoids : t -> Swsh_readers.Wooloo_flock.blob -> bool
(** Whether a blob is within 120 px of a blacklisted spot. *)

val moved : t -> Wooloo_push.point -> pushing:bool -> t
(** The step moved toward a target at this spot, pushing it or not. *)
