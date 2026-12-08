(** Reader: the Bag screen while using an item: open pocket, highlighted item
    row, whether the top row's icon is an Exp. Candy, item submenu on Use,
    quantity box, and party-column cursor.

    Language-independent: uses colour shares only. *)

type t = {
  pocket : int option;  (** the open pocket, 0 (Medicines) to 9 *)
  row : int option;  (** the highlighted list row, from 0 at the top *)
  top_candy : bool;  (** the top row's icon is an Exp. Candy *)
  submenu_on_use : bool;  (** the item's submenu, its cursor on Use *)
  quantity_box : bool;  (** the quantity box *)
  party_cursor : int option;  (** the party column's cursor, slot from 1 *)
}
(** What the Bag shows. *)

val other_items : int
(** The Other Items pocket: 4. *)

val pockets : int
(** How many pockets the row shows: 10. *)

val closed : t
(** No pocket open and nothing else read. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The pocket icons', list rows', top icon's, submenu's, quantity box's and
    party cursor's colour shares. *)

val read : Effects.measurements -> t
(** The Bag as above; {!closed}'s fields where nothing reads. *)
