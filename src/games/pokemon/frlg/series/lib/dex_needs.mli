(** A program's needs ledger ([needs.json], beside its [plans/] folder): how
    many shinies of each species it wants, with the reason and the checkpoint
    that catches it. Format ["gamepilot-dex-needs/1"]:
    [{"format", "game", "rule", "needs": [{"species", "wanted", "why",
     "checkpoint"}]}]. GamePilot's own. *)

val file_name : string
(** ["needs.json"]. *)

val path : plan_dir:string -> string
(** The ledger of the program whose plans are in [plan_dir]: [needs.json] in the
    folder above it. *)

val decode :
  where:string -> Yojson.Safe.t -> (Dex_targets.wanted, string) result
(** Each entry's species (lower-case) and wanted count (at least 1); a species
    listed twice is an error. *)

val load : plan_dir:string -> (Dex_targets.wanted, string) result
(** {!decode} of {!path}; a program without a ledger wants nothing ([Ok []]). *)
