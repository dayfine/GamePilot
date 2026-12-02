(** The box census on the game ({!Box_census_steps}): from the overworld facing
    a Pokémon Center's PC, every party member's summary (species and shiny star,
    {!Summary_paging}), then every slot of all 14 boxes. Each look is a frame: a
    summary page's species as {!Party_species.read_shown} reads it and its star
    as {!Frlg_readers.Shiny_star} (the fork's ShinySymbolDetector), else the PC
    screens as {!Pc_box_look.look} reads them; each press is
    {!Pc_deposit.press}. Each walked box's title frame is kept
    ([kept-box-<n>-1.png]) and read for the Stars wallpaper
    ({!Frlg_readers.Box_wallpaper}) and box title ({!Frlg_text.Box_title}) so
    {!Box_numbering} resolves absolute box numbers (1..14). New: the fork has no
    census. *)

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
    box and row-major position, each logged, then each species' {!count}, by
    species. Fails as [box_one_unread] or [box_numbers_disagree] (after logging
    the relative entries) when absolute box numbering cannot be resolved, or as
    [box_census] naming why. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [box_census], args
    [{"shiny_check": "all" | [<species>, ...], "ledger": [<line>, ...]}]: the
    summary is read for those species, the ledger's ({!Census_ledger.checks})
    and any slot PKMN DATA names no species for; then each ledger line's have is
    logged, and each Pokémon as a {!Census_ledger.entry_line}, which the series
    reads back from the run's log. *)
