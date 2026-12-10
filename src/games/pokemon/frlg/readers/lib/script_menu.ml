let tile = 8.

(* DrawMultichoiceMenu prints the rows and the arrow 2 pixels below the
   inside's top, 14 apart (MultichoiceList_PrintItems, Menu_InitCursor). *)
let row_offset = 2.
let row_pitch = 14.

(* The arrow fills x 145-150 and 9 rows from 2 below its row's top: its box is
   the inside's first tile across, which stops where the row's text starts. *)
let arrow_height = 12.

(* The inside's right margin, inside its last tile: no row's text reaches it.
   It ends with the last row's arrow box: a window of 4 rows is 7 tiles high
   (GetMCWindowHeight), so its inside ends 2 pixels above the 4th row's
   pitch. *)
let margin_inset = 6.
let margin_width = 4.

type t = { cursor : Cursor_column.t; margin_id : string; margin : Wire.box }

let tiles n = tile *. float_of_int n

let row_box ~pitch ~left ~top index =
  Game_pixels.box
    {
      x = tiles left;
      y = tiles top +. row_offset +. (pitch *. float_of_int index);
      w = tile;
      h = arrow_height;
    }

let margin_box ~pitch ~left ~top ~width ~rows =
  Game_pixels.box
    {
      x = tiles (left + width) -. margin_inset;
      y = tiles top +. 1.;
      w = margin_width;
      h = (pitch *. float_of_int (rows - 1)) +. arrow_height;
    }

(* Beside the last row's text: a row's text starts 8 pixels into the inside
   (MultichoiceList_PrintItems); the white read starts 4 pixels after it and
   stops 2 before the inside's right edge. *)
type beside = { text_left : float; gap : float; right_inset : float }

let beside = { text_left = 8.; gap = 4.; right_inset = 2. }

let beside_last_row ~pitch ~left ~top ~width ~rows ~text_px =
  let x =
    tiles left +. beside.text_left +. float_of_int text_px +. beside.gap
  in
  Game_pixels.box
    {
      x;
      y = tiles top +. row_offset +. (pitch *. float_of_int (rows - 1));
      w = tiles (left + width) -. beside.right_inset -. x;
      h = arrow_height;
    }

let make ?(pitch = row_pitch) ?last_row_text_px ~prefix ~left ~top ~width ~rows
    () =
  let margin =
    match last_row_text_px with
    | None -> margin_box ~pitch ~left ~top ~width ~rows
    | Some text_px -> beside_last_row ~pitch ~left ~top ~width ~rows ~text_px
  in
  {
    cursor =
      Cursor_column.make ~prefix (List.init rows (row_box ~pitch ~left ~top));
    margin_id = prefix ^ ".margin";
    margin;
  }

let probes t =
  (Solid_color.probe ~id:t.margin_id t.margin :: Cursor_column.probes t.cursor)
  @ Dialog.probes

(* Headroom on the Seagallop list's mGBA frames, each also shifted by
   dev/reader_fixtures/shift_frame.py (test_menu_readers.ml): the margin's
   channel sum is 690 at the least (is_white needs 500), its stddev 0 (at most
   10) and its distance from grey 0.013 at the most (0.08); the arrow's
   pixels reach 111 at the most (dark is up to 150) and the lightest pixel
   beside it 193 at the least, so its row's share stays 0.26 (0.10 needed)
   and every other row's 0. Dialog's edges sum 690 at the least (500) and its
   frame line 671 at the most (below 720). *)
let shows t m =
  Dialog.dialog_up m
  && Solid_color.holds m t.margin_id (fun s -> Solid_color.is_white s)

let cursor_row t m = if shows t m then Cursor_column.row t.cursor m else None

(* multichoice 19, 6: the inside one tile right of and below it, THREE ISLAND
   making it 11 tiles wide, moved left to end by tile 29 (the script's x plus
   the width at most 28). *)
let island_list_top = 7
let island_list_width = 11
let island_list_right = 29
let island_list_rows = 3

let seagallop_islands =
  make ~prefix:"seagallop_islands"
    ~left:(island_list_right - island_list_width)
    ~top:island_list_top ~width:island_list_width ~rows:island_list_rows ()

(* multichoice 19, 5 (VermilionCity_EventScript_ChooseSeagallopDestTriPass):
   the same width and right edge as the islands' list, one tile higher, with
   ONE ISLAND above them. *)
let vermilion_list_top = 6
let vermilion_list_rows = 4

let seagallop_vermilion =
  make ~prefix:"seagallop_vermilion"
    ~left:(island_list_right - island_list_width)
    ~top:vermilion_list_top ~width:island_list_width ~rows:vermilion_list_rows
    ()

(* The Rainbow Pass's lists with a ticket (VermilionCity_EventScript_HasMysticTicket
   and the two after it), placed by the script's multichoice x: "SEVII
   ISLANDS" is 13 glyphs of 6 pixels, 78, in the normal font (pokefirered
   src/text.c, sFontNormalLatinGlyphWidths), so each window is (78 + 9) / 8 + 1
   = 11 tiles wide (DrawVerticalMultichoiceMenu), moved left to end by tile
   28. That text reaches the inside's right margin, so the white read is
   beside EXIT, the last row, 24 pixels wide. *)
type ticket_lists = {
  width : int;
  right : int;
  both_x : int;  (** multichoice 13, 5 with both tickets *)
  mystic_x : int;  (** multichoice 17, 6 with the MysticTicket only *)
  aurora_x : int;  (** multichoice 13, 6 with the AuroraTicket only *)
  exit_px : int;  (** EXIT's text, 4 glyphs of 6 pixels *)
}

let ticket_lists =
  {
    width = 11;
    right = 28;
    both_x = 13;
    mystic_x = 17;
    aurora_x = 13;
    exit_px = 24;
  }

let ticket_list ~prefix ~x ~top ~rows =
  let t = ticket_lists in
  make ~last_row_text_px:t.exit_px ~prefix
    ~left:(min (x + 1) (t.right + 1 - t.width))
    ~top ~width:t.width ~rows ()

(* SEVII ISLANDS, NAVEL ROCK, BIRTH ISLAND, EXIT. *)
let seagallop_navel_birth =
  ticket_list ~prefix:"seagallop_navel_birth" ~x:ticket_lists.both_x ~top:6
    ~rows:4

(* SEVII ISLANDS, NAVEL ROCK, EXIT. *)
let seagallop_navel =
  ticket_list ~prefix:"seagallop_navel" ~x:ticket_lists.mystic_x ~top:7 ~rows:3

(* SEVII ISLANDS, BIRTH ISLAND, EXIT. *)
let seagallop_birth =
  ticket_list ~prefix:"seagallop_birth" ~x:ticket_lists.aurora_x ~top:7 ~rows:3

(* multichoice 20, 8, MULTICHOICE_SEAGALLOP_VERMILION
   (NavelRock_Harbor_EventScript_Sailor, BirthIsland_Harbor's): VERMILION,
   54 pixels, makes it (54 + 9) / 8 + 1 = 8 tiles wide; 20 + 8 is not past
   28, so its inside starts at tile (21, 9). VERMILION reaches the right
   margin too: the white read is beside EXIT. *)
type return_list = { left : int; top : int; width : int }

let return_list = { left = 21; top = 9; width = 8 }

let seagallop_return =
  make ~last_row_text_px:ticket_lists.exit_px ~prefix:"seagallop_return"
    ~left:return_list.left ~top:return_list.top ~width:return_list.width ~rows:2
    ()

(* The Rainbow Pass's destination page 0 (DrawSeagallopDestinationMenu,
   pokefirered src/script_menu.c): CreateWindowFromRect(17, 0, 11, 12), so
   the inside starts a tile right of and below it, as a multichoice's does,
   with the island lists' right edge; six rows 16 pixels apart
   (AddTextPrinterParameterized at i * 16 + 2, Menu_InitCursor's cursor
   height 16). *)
type destination_pages = {
  pitch : float;
  first_top : int;  (** page 0's inside *)
  first_rows : int;  (** four places, OTHER, EXIT *)
  second_top : int;  (** page 1's, after OTHER: two tiles lower *)
  second_rows : int;  (** three places, OTHER, EXIT *)
}

(* Page 1: CreateWindowFromRect(17, 2, 11, 10). Page 0's arrow on a row below
   its top reads on page 1 as one row higher, so page 0 is read first. *)
let destination_pages =
  {
    pitch = 16.;
    first_top = 1;
    first_rows = 6;
    second_top = 3;
    second_rows = 5;
  }

let destination_page ~prefix ~top ~rows =
  make ~pitch:destination_pages.pitch ~prefix
    ~left:(island_list_right - island_list_width)
    ~top ~width:island_list_width ~rows ()

let seagallop_destinations =
  destination_page ~prefix:"seagallop_destinations"
    ~top:destination_pages.first_top ~rows:destination_pages.first_rows

let seagallop_more_destinations =
  destination_page ~prefix:"seagallop_more_destinations"
    ~top:destination_pages.second_top ~rows:destination_pages.second_rows
