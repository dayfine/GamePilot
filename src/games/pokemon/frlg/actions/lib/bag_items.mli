(** Finding an item in the bag: the bag opened from the Start menu on a pocket
    with its cursor on the list's top row, then the item's row read by its name
    ({!Frlg_text.Line_reading}, the open pocket's names as candidates). The
    fork's open_bag_pocket_top and find_item_row_in_open_pocket
    (Programs/MailGlitch/PokemonFRLG_MailGlitchActions), driven by the bag's
    readers instead of counted presses. Item names and CANCEL are matched as
    English text. *)

val bag_row : int
(** BAG on the full Start menu: 2. *)

val display_name : string list -> string -> string option
(** The name among the pocket's names (["RETRO MAIL"]) that a plan's slug
    (["retro-mail"]) names, both compared by their letters and digits (é as e):
    ["THUNDERSTONE"] for ["thunder-stone"], ["KING'S ROCK"] for ["kings-rock"].
*)

val pocket_of_item : string -> Frlg_readers.Bag_screen.pocket
(** The pocket a slug's item sits in: Poké Balls for a name ending in ["-ball"],
    Key Items for a key item's name (["coin-case"]), else Items. (Berries are
    not looked up yet.) *)

val shown_rows : int
(** Rows the list shows: 6. *)

val scroll_row : int
(** The window row the cursor stops on going down: 3. *)

val taps_to_reveal : int -> int
(** Taps from the list's top before list row [k] (from 0) shows on the screen's
    bottom row: 0 while [k] is one of the first six, else [k - 2]. *)

val pocket_top : Frlg_readers.Bag_screen.pocket -> unit
(** In the open bag (the Start menu's or a battle's BAG): to the pocket and its
    list's top row. Fails as [no_bag] or [no_pocket]. *)

val turn_to : Frlg_readers.Bag_screen.pocket -> unit
(** In the open bag: to the pocket, its cursor where the pocket last left it.
    Fails as [no_bag] or [no_pocket]. *)

val to_top : unit -> unit
(** In the open pocket: UP until the cursor reads on the list's top row (none
    when it is there). Fails as [no_pocket]. *)

val open_pocket : Frlg_readers.Bag_screen.pocket -> unit
(** From the overworld: the bag open on the pocket, its cursor where the pocket
    last left it. *)

val open_pocket_top : Frlg_readers.Bag_screen.pocket -> unit
(** From the overworld: the bag open on the pocket (turned to by LEFT or RIGHT
    as its arrows read) with the cursor on the list's top row. Fails as [no_bag]
    or [no_pocket]. *)

val choose_in_item_menu : string -> int -> unit
(** Once the item's menu shows ({!Frlg_readers.Bag_screen.item_menu}) and 500 ms
    later (it drops an A sooner), the action on this row (from 0) chosen with A.
    Fails as [no_item_menu]. *)

val open_to_item : string -> unit
(** From the overworld: opens the item's pocket ({!open_pocket_top}) and moves
    the cursor onto the item ({!select}). Fails as {!open_pocket_top} and
    {!select} do. *)

val row_at_cursor : string -> int option
(** In the item's open pocket: the cursor's shown row (0..5) when that row reads
    the item's name, [None] when it reads another or none (a row that does not
    read yet is read again a few times). No tap. *)

val cursor_name : Frlg_readers.Bag_screen.pocket -> string option
(** In the open pocket: the name the cursor's row reads among the pocket's names
    and ["CANCEL"] (["SUPER ROD"]), [None] when it reads none (read again a few
    times first). No tap. *)

val use_selected : string -> int -> unit
(** In an open bag with the cursor on the item: the action on this row (from 0)
    of its item menu. Fails as [no_bag], [not_in_bag] (the cursor's row no
    longer reads the item: the last one was used) or [no_item_menu]. *)

val item_action : string -> int -> unit
(** From the overworld: the item selected in its pocket ({!open_to_item}) and
    the action on this row (from 0) of its menu (USE or CHECK or OPEN, GIVE,
    TOSS, CANCEL) chosen. Fails as {!open_to_item}, or as [no_item_menu]. *)

val item_action_press : string -> int -> Wire.command
(** As {!item_action} up to the action's A, which it returns unpressed: for a
    step whose settle watches the frames from that press on (the Escape Rope's
    USE starts its warp). *)

val count_on_row : int -> int option
(** The count on shown list row [row] (0..5; the Berry Pouch's 0..6), read in
    the small font; [None] where no count shows (a key item, CANCEL, an empty
    row). Not in the fork, whose bag reader (Menus/PokemonFRLG_ItemListReader)
    has its own digit templates. *)

val select : string -> unit
(** In the open pocket, from the list's top: the item the slug names found by
    reading the rows, then DOWN until the cursor's own row reads its name (a
    lost tap is tapped again). Fails as [not_in_bag] when the item is not in the
    pocket. *)

val found_count :
  Frlg_readers.Bag_screen.pocket -> (unit -> int option) -> int option
(** The count of an item found on a row of the pocket: 1 in Key Items, which
    pokefirered draws with no count (src/item_menu.c), else what the row's count
    reads. *)

val count : log:(string -> unit) -> string -> int option
(** From the overworld to the overworld: the item's count in the bag
    ({!found_count}); [Some 0] when the pocket lacks it, [None] when a row or
    the count did not read. Not in the fork, whose end check reads counts with
    its own bag reader. Fails as {!open_pocket_top}, or as [unknown_item]. *)

val list_row : string -> int option
(** In the item's open pocket, from the list's top: its row in the list (from
    0), the rows read down to it as {!select} reads them; [None] when the pocket
    does not hold it or a row does not read. The list may be left scrolled. *)

val count_in_pocket : string -> int option
(** {!count} in the open pocket, from the list's top: [Some 0] when the list
    reaches CANCEL first, [None] when a row or the count does not read. The
    cursor stays where the reading left it. *)
