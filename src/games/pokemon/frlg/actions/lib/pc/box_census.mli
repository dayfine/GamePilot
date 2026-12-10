(** The box census on the game ({!Box_census_steps}): from the overworld facing
    a Pokémon Center's PC, every party member's summary (species and shiny star,
    {!Summary_paging}), then every Pokémon of all 14 boxes, found by
    {!Frlg_readers.Pc_box_occupancy} and read as {!Party_species.read_shown},
    {!Frlg_readers.Shiny_star} (the fork's ShinySymbolDetector) and
    {!Pc_box_look.look} read them. Each walked box's title frame is kept and
    read ({!Frlg_readers.Box_wallpaper}, {!Frlg_text.Box_title}) so
    {!Box_numbering} resolves absolute box numbers. New: the fork has no census.
*)

type count = {
  species : string;
  total : int;  (** In the party and the boxes. *)
  shiny : int;  (** Of those whose summary was read, the ones with the star. *)
  unchecked : int;  (** Read by PKMN DATA only: shiny or not unknown. *)
  boxes : int list;
      (** Where they are: [-1] the party, else the box number
          ({!Box_census_steps.entry}), ascending. *)
}
(** One species' count. *)

val census :
  log:(string -> unit) -> check:(string -> bool) -> Box_census_steps.entry list
(** The party, then the boxes, back on the overworld: every Pokémon by absolute
    box and row-major position, each logged. Fails as [box_one_unread] or
    [box_numbers_disagree] when the box numbers cannot be resolved, or as
    [box_census] naming why. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [box_census], args
    [{"shiny_check": "all" | [<species>, ...], "ledger": [<line>, ...]}]: the
    summary is read for those species, the ledger's and any slot PKMN DATA names
    no species for; each Pokémon is logged for the series to read back. *)
