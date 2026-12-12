(** A sync plan printed: one JSON object, or a TSV view of its boxes. *)

val json : Sync_plan.t -> Yojson.Safe.t
(** The game, the counts, each box (its slots and how it moves), the ranges and
    passes with their estimated minutes, and the species needing an overflow
    copy. *)

val box_header : string list
(** The TSV view's columns. *)

val box_rows : Sync_plan.t -> string list list
(** One row per box to sync: the box, ["whole"] or its group count, and its
    unread, staying and moving slots, each list comma-separated. *)

val tsv : Sync_plan.t -> string
(** {!box_header} and {!box_rows}, tab-separated, one line each. *)
