(** Readers: FireRed's Start menu and its cursor. Ported from the fork's
    Menus/PokemonFRLG_StartMenuDetector and PokemonFRLG_SelectionArrowDetector's
    row boxes; where it differs, {!Cursor_column} counts the arrow's dark pixels
    per row instead of matching a template. The reader gives the row on screen:
    what that row is depends on the menu, which may be short. *)

val probes : Wire.probe_spec list

val cursor : Cursor_column.t
(** The seven row boxes left of the names. *)

val start_menu_open : Effects.measurements -> bool
(** The white top and left edges, with the arrow in a row. *)

val cursor_row : Effects.measurements -> int option
(** The arrow's row from 0 at the top while the menu is open; [None] when it is
    not. *)
