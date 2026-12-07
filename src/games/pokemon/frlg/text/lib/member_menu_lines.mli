(** Where the menu a party member opens over the party prints its rows, in game
    pixels, and the field moves it can list. Ported from the fork's
    Inference/Menus/PokemonFRLG_PartyMemberMenuReader.cpp ([row_box()],
    [FIELD_MOVE_NAMES]); rows count up from CANCEL, as the window grows upward.
    Where we differ: rows measured on mGBA (the fork's on a Switch capture, a
    pixel higher) and read with {!Line_reading} instead of OCR. *)

val max_rows : int
(** 8: SUMMARY, four field moves, SWITCH, ITEM and CANCEL (the fork's
    [MAX_ROWS]). *)

val row : int -> Text_lines.t
(** Row [k] (0 to {!max_rows} - 1) counted up from the bottom row (CANCEL, 0).
*)

val field_moves : string list
(** The moves a member's menu can list in blue, as slugs, in the order of pret
    pokefirered's [sFieldMoves] (src/party_menu.c): the fork's
    [FIELD_MOVE_NAMES], their names from {!Move_names}. *)
