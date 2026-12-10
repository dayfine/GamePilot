type t = { id : string; left : int; glyph_top : int; indent : int; width : int }
type row_grid = { first_top : int; pitch : int }

let game_width_px = 240
let game_width = float game_width_px
let game_height = 160.
let template_top = 1
let template_height = 12
let slack = 2
let list_grid = { first_top = 10; pitch = 16 }
let summary_move_grid = { first_top = 21; pitch = 28 }
let battle_message_grid = { first_top = 122; pitch = 16 }
let start_menu_grid = { first_top = 8; pitch = 15 }
let row_top g i = g.first_top + (g.pitch * i)

let bag_row i =
  {
    id = Printf.sprintf "bag.%d" i;
    left = 97;
    indent = 2;
    glyph_top = row_top list_grid i;
    width = 98;
  }

let tm_case_row i =
  {
    id = Printf.sprintf "tm_case.%d" i;
    left = 112;
    indent = 5;
    glyph_top = row_top list_grid i;
    width = 89;
  }

let summary_move i =
  {
    id = Printf.sprintf "summary_move.%d" i;
    left = 163;
    indent = 3;
    glyph_top = row_top summary_move_grid i;
    width = 75;
  }

(* The capitals from x 10, three below the cell's top as on the bag's list. *)
let battle_message i =
  {
    id = Printf.sprintf "battle_message.%d" i;
    left = 10;
    indent = 0;
    glyph_top = row_top battle_message_grid i;
    width = 208;
  }

(* Foe HP box name: fork's WildEncounterReader m_box_name (0.075, 0.120, 0.260). *)
let battle_foe_name =
  { id = "battle_foe_name"; left = 18; indent = 0; glyph_top = 19; width = 62 }

(* The names from x 184, the window's right edge at x 234. *)
let start_menu_row i =
  {
    id = Printf.sprintf "start_menu_name.%d" i;
    left = 184;
    indent = 2;
    glyph_top = row_top start_menu_grid i;
    width = 50;
  }

(* The info page's right pane (window left 15 tiles, top 2) prints the species
   at (47, 19). *)
let summary_species =
  { id = "summary_species"; left = 167; indent = 2; glyph_top = 35; width = 72 }

let digit_width = 6

let digit_cell id k ~left ~glyph_top =
  {
    id = Printf.sprintf "%s.%d" id k;
    left;
    indent = 0;
    glyph_top;
    width = digit_width;
  }

type digit_origins = {
  card_ones_left : int;
  card_money_top : int;
  card_dex_top : int;
  bag_message_left : int;
  bag_message_second_top : int;
  summary_level_left : int;
  summary_level_top : int;
  count_ones_left : int;
  berry_number_left : int;
  pokedex_number_left : int;
}

let digits =
  {
    card_ones_left = 138;
    card_money_top = 64;
    card_dex_top = 80;
    bag_message_left = 16;
    bag_message_second_top = 137;
    summary_level_left = 14;
    summary_level_top = 18;
    count_ones_left = 216;
    berry_number_left = 106;
    pokedex_number_left = 37;
  }

(* The card's window starts at (8, 8); the money string (the yen sign, 8 wide,
   then the digits) ends at x 136 of the window, the ones digit from 130. *)
let trainer_card_money_digit k =
  digit_cell "card_money" k
    ~left:(digits.card_ones_left - (digit_width * k))
    ~glyph_top:digits.card_money_top

(* The Pokedex count: window y 72, 16 below the money's 56. *)
let trainer_card_dex_digit k =
  digit_cell "card_dex" k
    ~left:(digits.card_ones_left - (digit_width * k))
    ~glyph_top:digits.card_dex_top

(* The bag's message window 5 starts at (16, 120); its second line's glyphs
   at y 137 (measured on mGBA by reading the Coin Case's count). *)
let bag_message_digit k =
  digit_cell "bag_message_digit" k
    ~left:(digits.bag_message_left + (digit_width * k))
    ~glyph_top:digits.bag_message_second_top

(* The level in the summary's top left, on every page: "Lv" (10 wide) at x 4,
   then the digits, left-aligned (measured on mGBA). *)
let summary_level_digit k =
  digit_cell "summary_level" k
    ~left:(digits.summary_level_left + (digit_width * k))
    ~glyph_top:digits.summary_level_top

let small_digit_width = 5

let small_digit_cell id ~left ~glyph_top =
  { id; left; indent = 0; glyph_top; width = small_digit_width }

let list_row_top row = row_top list_grid row

(* The list window starts at x 88; the count prints at x 110 as "×" (8 wide)
   and three digit cells. *)
let bag_count_digit row k =
  small_digit_cell
    (Printf.sprintf "bag_count.%d.%d" row k)
    ~left:(digits.count_ones_left - (small_digit_width * k))
    ~glyph_top:(list_row_top row)

(* The label at x 97: the No symbol (8 wide), CLEAR 1, then the digits. *)
let berry_pouch_number_digit row k =
  small_digit_cell
    (Printf.sprintf "pouch_number.%d.%d" row k)
    ~left:(digits.berry_number_left + (small_digit_width * k))
    ~glyph_top:(list_row_top row)

(* The phrase window at x 24; a row's first word after CLEAR 17. *)
let mail_grid = { first_top = 2; pitch = 16 }

let mail_field_one ~width =
  { id = "mail_field.1"; left = 41; indent = 0; glyph_top = 2; width }

let mail_field ~row ~left ~width =
  {
    id = Printf.sprintf "mail_field.r%d.x%d" row left;
    left;
    indent = 0;
    glyph_top = row_top mail_grid row;
    width;
  }

(* The lower panel's list window: window 2 at tile (1, 0), its rows 16 apart
   from y 96 scrolled so the top shown row is at 92. *)
type col_pair = { first : int; second : int }

let easy_chat_grid = { first_top = 92; pitch = 16 }

(* Words at x (13 j + 3) 8 of the window (at x 8), group names at 84 j + 10. *)
let easy_chat_word_cols = { first = 32; second = 136 }
let easy_chat_group_cols = { first = 18; second = 102 }

let easy_chat_word_lefts =
  [| easy_chat_word_cols.first; easy_chat_word_cols.second |]

let easy_chat_group_lefts =
  [| easy_chat_group_cols.first; easy_chat_group_cols.second |]

let easy_chat_rows = 4

let easy_chat_cell kind lefts ~row ~col ~width =
  {
    id = Printf.sprintf "easy_chat_%s.r%dc%d" kind row col;
    left = lefts.(col);
    indent = 0;
    glyph_top = row_top easy_chat_grid row;
    width;
  }

let easy_chat_word_cell = easy_chat_cell "word" easy_chat_word_lefts
let easy_chat_group_cell = easy_chat_cell "group" easy_chat_group_lefts

let box t : Wire.box =
  let x = float (t.left - t.indent - slack)
  and y = float (t.glyph_top + template_top - slack) in
  {
    x = x /. game_width;
    y = y /. game_height;
    w = float (t.width + (2 * slack)) /. game_width;
    h = float (template_height + (2 * slack)) /. game_height;
  }

(* The PC (pokefirered pokemon_storage_system_*.c, pc.inc's menus), measured
   on Switch captures and mGBA frames: the PC list and the storage menu
   from x 16, rows 16 apart, the capitals from y 13; a Pokémon's menu from x
   168, the capitals from y 45; PKMN DATA's window 0 at (0, 88) prints
   "/<species>" at (6, 14); the box screen's message window 1 at (88, 136)
   prints at (0, 2). *)
let pc_menu_grid = { first_top = 10; pitch = 16 }
let pc_mon_menu_grid = { first_top = 42; pitch = 16 }

let pc_menu_row i =
  {
    id = Printf.sprintf "pc_menu.%d" i;
    left = 16;
    indent = 2;
    glyph_top = row_top pc_menu_grid i;
    width = 104;
  }

let pc_mon_menu_left = 168

let pc_mon_menu_row i =
  {
    id = Printf.sprintf "pc_mon_menu.%d" i;
    left = pc_mon_menu_left;
    indent = 2;
    glyph_top = row_top pc_mon_menu_grid i;
    width = 60;
  }

let pc_withdraw_menu_row i =
  {
    (pc_mon_menu_row i) with
    id = Printf.sprintf "pc_withdraw_menu.%d" i;
    left = pc_mon_menu_left - Frlg_readers.Pc_screen.withdraw_shift;
    width = 68;
  }

(* Window 0 at (0, 88) prints it at (6, 14) ([PrintDisplayMonInfo]). *)
let pc_data_species =
  { id = "pc_data_species"; left = 6; indent = 2; glyph_top = 102; width = 72 }

let pc_data_level =
  { id = "pc_data_level"; left = 34; indent = 0; glyph_top = 117; width = 24 }

(* Window 1 at (88, 136) prints at (0, 2) ([PrintStorageMessage]). *)
let pc_message =
  { id = "pc_message"; left = 88; indent = 0; glyph_top = 138; width = 140 }

(* The Pokédex's numerical list: window at tile (2, 2), rows 14 apart from
   y 2, the names at x 56 and the No symbol at x 12, its digits 9 right. *)
let pokedex_list_rows = 9
let pokedex_grid = { first_top = 18; pitch = 14 }
let pokedex_list_row_top row = row_top pokedex_grid row

let pokedex_list_name row =
  {
    id = Printf.sprintf "pokedex_name.%d" row;
    left = 72;
    indent = 2;
    glyph_top = pokedex_list_row_top row;
    width = 62;
  }

let pokedex_list_number_digit row k =
  small_digit_cell
    (Printf.sprintf "pokedex_number.%d.%d" row k)
    ~left:(digits.pokedex_number_left + (small_digit_width * k))
    ~glyph_top:(pokedex_list_row_top row)

(* The naming screen's text entry: window WIN_TEXT_ENTRY at tile (8, 6),
   each character printed alone at x [8 i + base - 64] of the window and y 1,
   base = (240 - 8 max_chars) / 2 + 6 (pokefirered naming_screen.c,
   [DrawTextEntry], [NamingScreen_Init]). *)
type naming_geom = { pitch : int; glyph_top : int; centre : int }

let naming = { pitch = 8; glyph_top = 49; centre = 6 }

let naming_entry_cell ~max_chars i =
  {
    id = Printf.sprintf "naming_entry.%d" i;
    left =
      ((game_width_px - (naming.pitch * max_chars)) / 2)
      + naming.centre + (naming.pitch * i);
    indent = 0;
    glyph_top = naming.glyph_top;
    width = naming.pitch;
  }
