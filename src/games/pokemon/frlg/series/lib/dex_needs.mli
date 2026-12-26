(** FRLG's shiny living dex requirement ({!asset}), one file for every FRLG
    program. Format ["gamepilot-living-dex/1"]:
    [{"format", "game", "rule", "needs": [{"species", "wanted", "why",
     "checkpoint", "also", "evolve", "later", "only_in", "requires"}]}];
    ["also"]: the evolutions counted as the line; ["evolve"]: how they are
    reached (a level, a stone or a trade); ["later"]: copies kept for later
    games' evolutions; ["only_in"]: the one game that has the line;
    ["requires"]: what it needs beyond its catches. *)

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

type later = {
  keep : string;  (** The stage kept unevolved: the line's or an ["also"]. *)
  into : string;  (** What it evolves into in a later game. *)
  how : string;  (** How, in that game. *)
}
(** One ["later"] item: a copy kept for an evolution only later games have. *)

type entry = {
  line : Frlg_actions.Census_ledger.line;
  paths : (string * Frlg_actions.Evolve_catch.step list) list;
      (** Each stage its ["evolve"] reaches and the steps to it from the line's
          species (Eevee's three each one stone, Gengar's one trade). *)
  later : later list;
}
(** One line of the file. *)

type ledger = entry list
(** The file's lines, in its order. *)

val wanted_with_later : entry -> int
(** The line's [wanted] plus its ["later"] copies: what the save holds for this
    line when the copies for later games are kept too. *)

val totals_text : ledger -> string
(** ["192 wanted, 205 with the copies kept for later games"]: the sums of
    [wanted] and {!wanted_with_later}. *)

val lines_of : ledger -> Frlg_actions.Census_ledger.line list
(** Each entry's line. *)

val decode_ledger :
  ?game:game -> where:string -> Yojson.Safe.t -> (ledger, string) result
(** Each entry, in the file's order; with [game], those ["only_in"] the other
    game left out. A step's ["from"] is a stage reached before; its ["trade"] is
    [null] or a {!Frlg_actions.Evolve_catch.trade_items}; a ["later"]'s ["keep"]
    is the line's species or an ["also"]. Errors as {!decode}. *)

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

val exclusives_of_both : game -> (Dex_targets.exclusives, string) result
(** {!exclusives} of [game] and of the other game, for a [game] save. *)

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
