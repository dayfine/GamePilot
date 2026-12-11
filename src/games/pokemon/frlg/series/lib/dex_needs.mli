(** FRLG's shiny living dex requirement ({!asset}), one file for every FRLG
    program. Format ["gamepilot-living-dex/1"]:
    [{"format", "game", "rule", "needs": [{"species", "wanted", "why",
     "checkpoint", "also", "evolve", "only_in", "requires"}]}]; ["also"]: the
    evolutions counted as the line; ["evolve"]: how they are reached;
    ["only_in"]: the one game that has the line (both when absent);
    ["requires"]: what it needs beyond the save's own catches. *)

val asset : string
(** ["src/games/pokemon/frlg/assets/shiny_living_dex.json"], from the repo root.
*)

(** The save's game: a line ["only_in"] the other game is not wanted. *)
type game = Firered  (** ["firered"]. *) | Leafgreen  (** ["leafgreen"]. *)

val game_of_options : Run_options.t -> (game, string) result
(** The run's [game] option ({!Frlg_actions.Census_ledger.game_declared}),
    [Firered] when not given; [Error] on any other value. *)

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

val decode_ledger :
  ?game:game -> where:string -> Yojson.Safe.t -> (ledger, string) result
(** Each entry, in the file's order; with [game], those ["only_in"] the other
    game left out. Each ["evolve"] step's ["from"] is the line's species or a
    stage reached before; an ["only_in"] names [firered] or [leafgreen]. Errors
    as {!decode}. *)

val load_ledger : ?game:game -> unit -> (ledger, string) result
(** {!decode_ledger} of {!asset}. *)

val decode_exclusives :
  game:game -> where:string -> Yojson.Safe.t -> (string list, string) result
(** [game]'s version exclusives: the species of each line ["only_in"] [game],
    its ["also"] stages after it, in the file's order. Errors as
    {!decode_ledger}. *)

val exclusives : game -> (string list, string) result
(** {!decode_exclusives} of {!asset}: what [--options target=version-exclusive]
    catches on a [game] save. *)

val decode_lines :
  where:string ->
  Yojson.Safe.t ->
  (Frlg_actions.Census_ledger.line list, string) result
(** Each entry as a census line, in the file's order; errors as {!decode}. *)

val load_lines :
  ?game:game -> unit -> (Frlg_actions.Census_ledger.line list, string) result
(** The lines of {!load_ledger}. *)

val wanted_of : Frlg_actions.Census_ledger.line list -> Dex_targets.wanted
(** Each line's species and wanted count. *)

val load : unit -> (Dex_targets.wanted, string) result
(** {!decode} of {!asset}. *)
