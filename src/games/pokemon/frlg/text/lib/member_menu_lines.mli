(** Where the menu a party member opens over the party prints its rows, in game
    pixels, and the field moves it can list. Ported from the fork's
    Inference/Menus/PokemonFRLG_PartyMemberMenuReader.cpp ([row_box()],
    [FIELD_MOVE_NAMES]): the window grows upward from the bottom right corner
    with each field move the member knows (pokefirered party_menu.c,
    [SetPartyMonFieldSelectionActions]), so its rows are counted up from its
    bottom row, CANCEL. Where we differ: the fork measured the rows on a Switch
    capture (CANCEL's text from y 140); these are measured on mGBA (a MIMIEN's
    SUMMARY, SURF, STRENGTH, SWITCH, ITEM, CANCEL, 2026-11-23: the names from x
    160, CANCEL's capitals from y 141, rows 16 apart), and read with
    {!Line_reading} instead of the fork's OCR. *)

val max_rows : int
(** 8: SUMMARY, four field moves, SWITCH, ITEM and CANCEL (the fork's
    [MAX_ROWS]). *)

val row : int -> Text_lines.t
(** Row [k] (0 to {!max_rows} - 1) counted up from the bottom row (CANCEL, 0).
*)

val field_moves : string list
(** The moves a member's menu can list in blue, as slugs, in the order of pret
    pokefirered's field move table (src/party_menu.c, [sFieldMoves]): Flash,
    Cut, Fly, Strength, Surf, Rock Smash, Waterfall, Teleport, Dig, Milk Drink,
    Softboiled, Sweet Scent. The fork's [FIELD_MOVE_NAMES] (it writes the names
    beside them; here they come from {!Move_names}). *)
