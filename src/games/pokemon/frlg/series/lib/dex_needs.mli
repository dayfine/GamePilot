(** A program's needs ledger ([needs.json], beside its [plans/] folder): how
    many shinies of each species it wants, the reason and the checkpoint that
    catches it. Format ["gamepilot-dex-needs/1"]:
    [{"format", "game", "rule", "needs": [{"species", "wanted", "why",
     "checkpoint", "also", "evolve", "requires"}]}]; optional ["also"]: the
    evolutions this line supplies, which a census counts as it
    ({!Frlg_actions.Census_ledger.line}); ["evolve"]: how they are reached (a
    level or a stone); ["requires"]: what it needs beyond FireRed's catches. *)

val file_name : string
(** ["needs.json"]. *)

val path : plan_dir:string -> string
(** The ledger of the program whose plans are in [plan_dir]: [needs.json] in the
    folder above it. *)

val decode :
  where:string -> Yojson.Safe.t -> (Dex_targets.wanted, string) result
(** Each entry's species (lower-case) and wanted count (at least 1); a species
    listed twice is an error. *)

val decode_lines :
  where:string ->
  Yojson.Safe.t ->
  (Frlg_actions.Census_ledger.line list, string) result
(** Each entry as a census line, in the file's order; errors as {!decode}. *)

val load_lines :
  plan_dir:string -> (Frlg_actions.Census_ledger.line list, string) result
(** {!decode_lines} of {!path}; no ledger, no lines. *)

val wanted_of : Frlg_actions.Census_ledger.line list -> Dex_targets.wanted
(** Each line's species and wanted count. *)

val load : plan_dir:string -> (Dex_targets.wanted, string) result
(** {!decode} of {!path}; a program without a ledger wants nothing ([Ok []]). *)
