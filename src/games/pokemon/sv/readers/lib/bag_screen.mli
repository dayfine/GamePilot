(** Reader: the Bag as an item is used from it (console A, 2026-12-05, 1080p,
    Scarlet in Traditional Chinese and Violet in English, the Other Items
    pocket): which pocket is open, the item list's highlighted row and whether
    the top row is an Exp. Candy, the item's submenu, the quantity box, and the
    party column's cursor when the game asks whom to use the item on.
    Language-independent: colours only.

    Pockets: ten icons in a row at the top, centred at x 660 then 66.5 apart
    (Medicines, Poké Balls, Battle Items, Berries, Other Items, TMs, Treasures,
    Picnic Items, Ingredients, Key Items), y 100 to 140. The open pocket's icon
    is yellow (red 190 up, green 150 up, blue 90 at most): 45 to 48% of its 40
    px box, the others none. A pocket reads open when one box is 25% yellow and
    every other under 15% (the evolution's shelf, behind no Bag, lights three at
    38 to 47%).

    The list: rows centred at y 219 then 79.7 apart. A highlighted row is a
    yellow bar; read on x 440 to 560, 20 px tall: 61 to 96% yellow with its
    name's text over it, none on other rows; read as 40%. While a message dims
    the list the bar reads 13 to 53%, either side of that: read the row only
    with no message showing. The top row's icon (x 284 to 332, y 198 to 242) is
    an Exp. Candy when 10% of it is a candy's pale cyan (red 100 to 215, green
    190 up, blue 210 up): Exp. Candy S 18 to 19%, M 27%; a PP Up, Moon Stone or
    Fire Stone 3% at most. Every Exp. Candy (XS to XL) is drawn in that cyan;
    only S and M were measured. They sort first in the pocket sorted by type.

    The submenu (A on an item): a white panel beside the row, its first row
    (Use) highlighted. Read as the Use row's strip (x 700 to 900, y 255 to 290)
    50% yellow (74 to 94%) and a blank part of the panel (x 790 to 940, y 405 to
    445, right of Cancel) 45% light (each channel 200 up). The quantity box
    (after the party member is chosen): a white box over the top row's count,
    read on x 920 to 975, y 200 to 240 between its x and its number, 60% light
    (95 to 100%; 22% at most otherwise).

    The party column's cursor (whom to use it on): the green-to-yellow triangle
    left of the members, read as the share of green (green 170 up, blue 120 at
    most) on x 18 to 78 and 55 px tall from y 190 for slot 1, 134 lower per
    slot: 25 to 27% on the slot it is on, 1% at most elsewhere; read as 12%.
    Only slot 1 was measured; slots 2 to 6 follow the members' 134 px pitch. *)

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
