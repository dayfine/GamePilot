(** The running [advance_offset] estimate of a static encounter press, learnt
    from calibration catches: each catch whose Summary names the advance hit
    ({!Static_miss_search.Hit}) implies the offset that would have hit the aim
    (the offset used plus the miss), and the estimate is the median of the last
    {!max_history}, so one misread catch does not move it.

    GamePilot's own, after the rolling window of FRLG's
    [Frlg_rng.Rolling_calibrator] (which averages; a median suits whole advances
    and a short history better). Kept per console, target and trigger model by
    whoever stores it: an offset fitted on one model does not carry over to the
    other ({!Static_targets.t.advances_after_chamber_confirm}). *)

type t
(** Implied offsets, newest first, at most {!max_history}. *)

val max_history : int
(** How many catches the estimate remembers: 10, the newest. Older ones fall
    out, so a console whose timing drifts is followed within a session. *)

val max_miss : int
(** 10: a miss further than this is dropped as a misread (the calibration table
    and the search reach no further). *)

val empty : t
(** No calibration yet. *)

val record : t -> used_offset:int -> miss:int -> t
(** Adds the offset implied by one catch: [used_offset + miss], [miss] being the
    hit advance minus the aimed one. Drops the oldest past {!max_history};
    unchanged when [abs miss > max_miss]. *)

val estimate : t -> int option
(** The median implied offset (of an even count's two middles, the one nearer 0:
    the smaller correction); [None] with no catch recorded. *)

val implied_offsets : t -> int list
(** Newest first, for storing. *)

val of_implied_offsets : int list -> t
(** The history stored by {!implied_offsets}, newest first; the oldest beyond
    {!max_history} are dropped. *)
