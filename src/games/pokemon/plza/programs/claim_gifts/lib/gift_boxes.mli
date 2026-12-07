(** The Boxes opened on Box 1, a gift in party slot 6 moved to its slot there,
    and the gifts' slots read, from the main menu back to it. Leaving on Box 1
    makes it the box the game puts a gift in when the party is full.

    A gift is known by where the game puts it, not by its species (no reader
    reads that): into a party of five it lands in party slot 6, so the Pokémon
    there counts as the first gift whose slot is empty (party slot 6 must hold a
    gift, not the player's own), and a Pokémon in a gift's slot as that gift. *)

(** What a slot read. *)
type slot_read = Box_cursor.cell =
  | Filled  (** A Pokémon is there. *)
  | Empty  (** No Pokémon is there. *)
  | Not_read of string  (** Why it was not read. *)

type settled = {
  reads : (Plza_gift_catalog.Gift_catalog.box_slot * slot_read) list;
      (** Each gift's slot as read last, in the order given. *)
  moved : bool;  (** Party slot 6's Pokémon was carried into a gift's slot. *)
}
(** What came of it. *)

val settle :
  log:(string -> unit) ->
  Plza_gift_catalog.Gift_catalog.box_slot list ->
  (settled, string) result
(** From the main menu: the gifts' slots, in the order their gifts are received
    (a slot outside Box 1 is [Not_read]), settled as above. [Error] when the
    Boxes, Box 1's title or the main menu do not show, or party slot 6 reads
    neither holding a Pokémon nor empty. *)
