(** Reader: the Bag as an item is used from it: which pocket is open, the item
    list's highlighted row and whether the top row is an Exp. Candy, the item's
    submenu, the quantity box, and the party column's cursor when the game asks
    whom to use the item on. Language-independent: colours only.

    Pockets: ten icons in a row at the top (Medicines, Poké Balls, Battle Items,
    Berries, Other Items, TMs, Treasures, Picnic Items, Ingredients, Key Items).
    The open pocket's icon is yellow; a pocket reads open when its box is 25%
    yellow and every other under 15% (an open icon reads 45 to 48%; the
    evolution's shelf, behind no Bag, lights three at up to 47%).

    The list: a highlighted row is a yellow bar, read as 40% yellow (61 to 96%
    with its name over it). A message dims the bar to 13 to 53%, so the row is
    read only with no message showing. The top row's icon is an Exp. Candy when
    10% of it is a candy's pale cyan (S and M read 18 to 27%, other items 3% at
    most); every Exp. Candy is drawn in that cyan, and they sort first in the
    pocket sorted by type.

    The submenu (A on an item): a white panel beside the row, its Use row read
    50% yellow and a blank part of the panel 45% light. The quantity box (after
    the party member is chosen): a white box over the top row's count, read 60%
    light (95 to 100% shown, 22% at most otherwise).

    The party column's cursor: the green-to-yellow triangle left of the members,
    read 12% green on its slot (25 to 27% there, 1% at most elsewhere); the
    slots follow the members' 134 px pitch. *)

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
