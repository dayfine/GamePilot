(** The slot audit as files: the tracked record, a TSV with one row per slot
    ([national_dex], [box], [slot], then one column per game holding [moved],
    [marked], [refused], [empty] or [-] for unread), and one sync's
    observations, a JSON object
    [{"game", "boxes": [{"box", "moved", "marked", "refused", "empty"}]}] whose
    four lists hold slot numbers (each may be left out). *)

val header : string list
(** The TSV's column names. *)

val rows : Slot_audit.t -> string list list
(** The record's rows, by box and slot; [national_dex] is the living dex's
    number for the slot, or [-] outside the odd boxes. *)

val to_tsv : Slot_audit.t -> string
(** {!header} and {!rows}, tab-separated, one line each. *)

val of_tsv : string -> (Slot_audit.t, string) result
(** The record a TSV holds; [national_dex] is not read back. An error names the
    line that is not a row of {!header}'s columns. *)

val observations :
  Yojson.Safe.t ->
  (Slot_audit.game * Slot_audit.observation list, string) result
(** One sync's observations and the game it connected to; an error names a slot
    outside 1 to {!Home_dex_plan.Home_box.capacity} or listed under two
    outcomes. *)

val observations_json :
  Slot_audit.game -> Pokemon_home.Box_observation.t list -> Yojson.Safe.t
(** What a sync run saw of its boxes ({!Pokemon_home.Box_sync.run_ranges}) under
    the game, as the JSON {!observations} reads. *)

val log_prefix : string
(** ["home-sync-observations: "]: what a run's log line of observations starts
    with. *)

val log_lines :
  Slot_audit.game -> Pokemon_home.Box_observation.t list -> string list
(** One log line per box: {!log_prefix}, then that box's {!observations_json} on
    one line. *)

val observations_of_text :
  string -> (Slot_audit.game * Slot_audit.observation list, string) result
(** The observations in a file's text: a run's log (every line holding
    {!log_prefix}, together; an error when they name two games), or, with no
    such line, one {!observations} JSON. *)
