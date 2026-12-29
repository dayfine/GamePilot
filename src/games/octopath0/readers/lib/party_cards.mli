(** The eight cards beside the ship's menu: who stands where and their HP and
    SP, and the money above them. Its probes send the numbers' pixels: subscribe
    them only for a read. *)

type points = { now : int; most : int }
(** HP or SP, as the card writes it. *)

type card = { member : Character.t; hp : points; sp : points }
(** One card. *)

val name_probes : picture:Wire.box -> Wire.probe_spec list
(** The name on every card. *)

val player_probes :
  names:Screen_template.names -> picture:Wire.box -> Wire.probe_spec list
(** The padlock on the player's card, for {!player}. *)

val number_probes : picture:Wire.box -> Wire.probe_spec list
(** The numbers' pixels: HP and SP of each card, and the money. *)

val money_probe : picture:Wire.box -> Wire.probe_spec list
(** The money's pixels alone; {!number_probes} has them too. *)

val player : Effects.measurements -> (Party_place.t * Character.t) option
(** The player's own character: the card with the padlock, and the name on it as
    the text model spells it, which may be a letter off. The player types that
    name, so no program can know it; with it in the [party], {!members} finds
    the card again. *)

val members :
  party:Character.t list ->
  Effects.measurements ->
  (Party_place.t * Character.t) list option
(** Who stands in each of the eight places; [None] unless every card shows one
    of the party's names and each of them is on one. *)

val cards :
  party:Character.t list ->
  Effects.measurements ->
  (Party_place.t * card) list option
(** The eight cards with their numbers; [None] unless all of them read. *)

val money : party:Character.t list -> Effects.measurements -> int option
(** The money held; [None] unless {!members} reads, because a battle shows a
    member's HP in the same place. Not shown on the formation page. *)
