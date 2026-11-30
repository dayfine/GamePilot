(** A party member's menu read for its field moves: SUMMARY, the moves in blue
    (FLY, CUT, ...), then SWITCH, ITEM (or MAIL) and CANCEL (pokefirered
    party_menu.c, [SetPartyMonFieldSelectionActions]). Ported from the fork's
    Inference/Menus/PokemonFRLG_PartyMemberMenuReader.h and .cpp
    ([PartyMemberMenu], [read_party_member_menu()]).

    Where we differ: the fork tells a field move's row from a plain one by its
    blue and needs the shape SUMMARY, field moves, two or more plain rows; here
    the window's rows are counted by {!Frlg_readers.Member_menu.rows} (four plus
    one per field move), so the rows between SUMMARY and the last three are the
    field moves, and an egg's three-row menu reads as no menu. Each name is
    matched against the field moves' names in the game's font
    ({!Frlg_text.Line_reading}, {!Frlg_text.Member_menu_lines}) instead of the
    fork's OCR, in English only, as the fork. *)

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

val of_rows : rows:int -> name:(int -> string option) -> t
(** The menu of [rows] rows, each field move's row (counted up from CANCEL's 0,
    as {!Frlg_text.Member_menu_lines.row}) named by [name]. *)

val read : unit -> t option
(** The member's menu on the latest frame, its field moves' names read; [None]
    when no menu shows. The caller has {!Frlg_readers.Member_menu.probes}
    subscribed. *)
