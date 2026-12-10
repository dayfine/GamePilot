(** FireRed's shiny living dex requirement, one file for every FRLG program
    ({!asset}); what a save holds is its box census, not this. Format
    ["gamepilot-living-dex/1"], the same for any Pokémon game:
    [{"format", "game", "rule", "needs": [{"species", "wanted", "why",
     "checkpoint", "also", "evolve", "requires"}]}]; ["also"]: the evolutions
    this line supplies, counted as it ({!Frlg_actions.Census_ledger.line});
    ["evolve"]: how they are reached; ["requires"]: what it needs beyond
    FireRed's catches. *)

val asset : string
(** ["src/games/pokemon/frlg/assets/shiny_living_dex.json"], from the repo root.
*)

val decode :
  where:string -> Yojson.Safe.t -> (Dex_targets.wanted, string) result
(** Each entry's species (lower-case) and wanted count (at least 1); a species
    listed twice is an error. *)

type ledger =
  (Frlg_actions.Census_ledger.line
  * (string * Frlg_actions.Evolve_catch.step list) list)
  list
(** Each line with each stage its ["evolve"] reaches and the steps to it from
    the line's species (Eevee's three each one stone). *)

val decode_ledger : where:string -> Yojson.Safe.t -> (ledger, string) result
(** Each entry, in the file's order; each ["evolve"] step's ["from"] is the
    line's species or a stage reached before. Errors as {!decode}. *)

val load_ledger : unit -> (ledger, string) result
(** {!decode_ledger} of {!asset}. *)

val decode_lines :
  where:string ->
  Yojson.Safe.t ->
  (Frlg_actions.Census_ledger.line list, string) result
(** Each entry as a census line, in the file's order; errors as {!decode}. *)

val load_lines : unit -> (Frlg_actions.Census_ledger.line list, string) result
(** {!decode_lines} of {!asset}. *)

val wanted_of : Frlg_actions.Census_ledger.line list -> Dex_targets.wanted
(** Each line's species and wanted count. *)

val load : unit -> (Dex_targets.wanted, string) result
(** {!decode} of {!asset}. *)
