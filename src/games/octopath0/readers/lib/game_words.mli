(** The words the readers expect on the screen: the Traditional Chinese game's
    (zh-Hant). Another language of the game needs its own list here and nothing
    else; characters' names come from the program. *)

type 'a t = (string * 'a) list
(** Words and what each means, for {!Screen_text.find}. *)

val main_menu : string
(** The main menu's title. *)

val recovery : string
(** The title of the page of healers. *)

val formation : string
(** The title of the page where members change places. *)

val items : string
(** The bag's title. *)

val healing_items : string
(** The heading of the bag's tab of healing items. *)

val landing : string
(** The prompt beside the ship at an island. *)

val received : string
(** The start of the message that money came in. *)

val no_escape : string list
(** The message of a failed escape, also as the text model spells it: it reads
    some characters as their simplified forms. *)

val escaped : string list
(** The message of an escape, also as the text model spells it. *)

val every : string list -> 'a -> 'a t
(** The same meaning for each spelling. *)

val healing_item_names : Healing_item.t option t
(** The {!Healing_item} items; [None] for the items whose names hold one of
    theirs, which are other items, and for the hint that covers the row under
    the hand's. *)

val names : Character.t list -> Character.t t
(** The characters by their names. *)
