(** The eight cards beside the ship's menu: who stands where and their HP and
    SP, and the money above them. Its probes send the numbers' pixels: subscribe
    them only for a read. *)

type points = { now : int; most : int }
(** HP or SP, as the card writes it. *)

type card = { member : Character.t; hp : points; sp : points }
(** One card. *)

val name_probes :
  cast:Party_cast.t ->
  names:Screen_template.names ->
  picture:Wire.box ->
  Wire.probe_spec list
(** The name of each of the cast's [members] on every card. *)

val number_probes : picture:Wire.box -> Wire.probe_spec list
(** The numbers' pixels: HP and SP of each card, and the money. *)

val money_probe : picture:Wire.box -> Wire.probe_spec list
(** The money's pixels alone; {!number_probes} has them too. *)

val members :
  cast:Party_cast.t ->
  Effects.measurements ->
  (Party_place.t * Character.t) list option
(** Who stands in each of the eight places; [None] unless every card shows one
    name and each of the cast's [members] is on one. *)

val cards :
  cast:Party_cast.t ->
  Effects.measurements ->
  (Party_place.t * card) list option
(** The eight cards with their numbers; [None] unless all of them read. *)

val money : cast:Party_cast.t -> Effects.measurements -> int option
(** The money held; [None] unless {!members} reads, because a battle shows a
    member's HP in the same place. Not shown on the formation page. *)
