(** Reader: a script's multichoice window and its selection arrow (pokefirered
    src/script_menu.c, DrawMultichoiceMenu), shown over the white text box that
    asked. Not in the fork. A window is placed by its inside's tiles, one tile
    right of and below the script's [multichoice x, y], moved left to end by
    tile 28. *)

type t
(** One multichoice window. *)

val make :
  ?pitch:float ->
  ?last_row_text_px:int ->
  prefix:string ->
  left:int ->
  top:int ->
  width:int ->
  rows:int ->
  unit ->
  t
(** The window whose inside starts at tile ([left], [top]), [width] tiles wide,
    [rows] choices [pitch] pixels apart (14 if not given); probe ids start with
    [prefix]. Its white margin is beside every row, or beside the last row's
    text, [last_row_text_px] wide, when a row's text reaches the right edge. *)

val probes : t -> Wire.probe_spec list
(** The window's white margin, its arrow's row boxes and {!Dialog.probes}. *)

val cursor_row : t -> Effects.measurements -> int option
(** The arrow's row from 0 at the top while the window shows: the text box up,
    the inside's right margin white beside every row, one row clearly holding
    the arrow ({!Cursor_column}). [None] otherwise. *)

val seagallop_islands : t
(** The Seagallop sailor's list of two islands and EXIT, at One or Two Island's
    harbor (pokefirered EventScript_ChooseDestFromOneIsland and
    ...FromTwoIsland). Its width comes from the English "THREE ISLAND": another
    language moves the window and the arrow column. *)

val seagallop_vermilion : t
(** The Vermilion Harbor sailor's list with the Tri-Pass: ONE, TWO and THREE
    ISLAND, then EXIT (MULTICHOICE_SEAGALLOP_123). The Rainbow Pass's list is
    another menu, not read. *)

val seagallop_navel_birth : t
(** The Vermilion sailor's list with the Rainbow Pass and both tickets: SEVII
    ISLANDS, NAVEL ROCK, BIRTH ISLAND, EXIT (MULTICHOICE_SEVII_NAVEL_BIRTH). Its
    window holds {!seagallop_birth}'s place, so read it first. *)

val seagallop_navel : t
(** The same with the MysticTicket only: SEVII ISLANDS, NAVEL ROCK, EXIT
    (MULTICHOICE_SEVII_NAVEL). *)

val seagallop_birth : t
(** The same with the AuroraTicket only: SEVII ISLANDS, BIRTH ISLAND, EXIT
    (MULTICHOICE_SEVII_BIRTH). *)

val seagallop_return : t
(** The sailor's list at Navel Rock's or Birth Island's harbor: VERMILION, EXIT
    (MULTICHOICE_SEAGALLOP_VERMILION). *)

val seagallop_destinations : t
(** A Sevii sailor's list with the Rainbow Pass, page 0 of the destination pages
    (DrawSeagallopDestinationMenu): VERMILION and ONE to FOUR ISLAND less the
    harbor sailed from, OTHER, EXIT, 16 pixels apart. *)
