(** What pokemon_home.bank-plza moves: each Pokémon gift of PLZA's gift catalog
    ({!Plza_gift_catalog.Gift_catalog}), from its slot in the game's Box 1
    (where plza.claim-gifts leaves it) to the first empty slot of its HOME
    boxes, in the catalog's order ({!Pokemon_home.Box_moves.t}). Items-only
    gifts are not moved. Expired gifts are skipped by claim-gifts' own rule
    ({!Plza_gift_catalog.Gift_catalog.expired}); any other is moved, so a gift
    claim-gifts failed to claim fails the bank at its empty slot, not unseen. *)

type t = {
  moves : Pokemon_home.Box_moves.t list;
      (** The moves, named by each gift's name for log lines. *)
  skipped : string list;
      (** A log line for each expired gift left out
          ({!Plza_gift_catalog.Gift_catalog.skipped_line}). *)
}
(** One run's moves. *)

val of_catalog :
  today:Plza_gift_catalog.Gift_catalog.date ->
  Plza_gift_catalog.Gift_catalog.t ->
  (t, string) result
(** The moves on [today] (the host's day, UTC, as claim-gifts gets it); [Error]
    when a gift's slot is not in Box 1 (slots 1 to 30), no gift has a Pokémon,
    or every one has expired. *)
