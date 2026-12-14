(** A party member's menu read for its field moves: SUMMARY, the moves in blue
    (FLY, CUT, ...), then SWITCH, ITEM (or MAIL) and CANCEL (pokefirered
    party_menu.c, [SetPartyMonFieldSelectionActions]). Ported from the fork's
    Inference/Menus/PokemonFRLG_PartyMemberMenuReader.h and .cpp
    ([PartyMemberMenu], [read_party_member_menu()]). Unlike the fork, the rows
    are counted ({!Frlg_readers.Member_menu.rows}), not told by their blue, and
    each name is matched in the game's font ({!Frlg_text.Member_menu_lines}),
    not OCR'd; English only, as the fork. A lone member's menu has no SWITCH
    row; {!read} tells by reading that row's name. *)

type t = {
  field_moves : string option list;
      (** The field moves' slugs (["fly"], ["rock-smash"]) from the top; [None]
          for a row whose name was not read. *)
}
(** A member's menu as read: the fork's [PartyMemberMenu]. *)

val plain_rows : int
(** 4: SUMMARY, SWITCH, ITEM (or MAIL) and CANCEL. *)

val row_of : t -> string -> int option
(** The row of the move, counted from SUMMARY's row 0; [None] if the menu does
    not list it. *)

val all_read : t -> bool
(** Every field move's name was read. *)

val of_rows : switch:bool -> rows:int -> name:(int -> string option) -> t
(** The menu of [rows] rows, each field move's row (counted up from CANCEL's 0,
    as {!Frlg_text.Member_menu_lines.row}) named by [name]. [switch]: the menu
    has a SWITCH row; a lone member's has none (pokefirered
    [SetPartyMonFieldSelectionActions]). *)

val read : unit -> t option
(** The member's menu on the latest frame, its field moves' names read; [None]
    when no menu shows. The caller has {!Frlg_readers.Member_menu.probes}
    subscribed. *)
