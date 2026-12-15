(* Writes the probe specs the text fixtures are made from, for the daemon's
   offline [probe_images] tool: one spec per screen, every line of the screen
   times every candidate it may show, with each candidate's template as a PNG
   next to the spec (probe_images takes a template path relative to the spec).

     dune exec games/pokemon/frlg/text/test/write_text_probe_spec.exe -- <dir>

   writes <dir>/<screen>.json and <dir>/<screen>/<n>.png. regen_fixtures.sh
   runs it. *)

open Frlg_text

let required path =
  match Repo_io.Repo_files.locate path with
  | Some p -> p
  | None -> failwith ("not found from here: " ^ path)

let glyphs = Glyph_table.load (required Data_files.glyph_table)
let small_glyphs = Glyph_table.load (required Data_files.small_glyph_table)
let items = Item_names.load (required Data_files.item_names_eng)

let tm_moves =
  Tm_moves.names (Tm_moves.load (required Data_files.tm_hm_moves_eng))

let move_names =
  Move_names.load (required (Data_files.move_names ~language:"eng"))

let moves = List.map snd move_names

(* A member's menu: its field moves in blue, and its plain rows. *)
let member_menu_names =
  List.filter_map (Move_names.name move_names) Member_menu_lines.field_moves
  @ [ "SUMMARY"; "SWITCH"; "ITEM"; "MAIL"; "CANCEL" ]

let rows n line = List.init n line

let cells ~rows ~cells cell =
  List.concat (List.init rows (fun r -> List.init cells (cell r)))

let species =
  List.map snd (Species_names.load (required Data_files.species_names_eng))

let dark = Line_reading.ink

(* The Kanto Pokédex's species: the first 151 in the game's order. *)
let kanto_species = 151

(* The overworld message box's lines the fixtures show, whole, and the whole
   lines of the pages they show half printed, so a half-printed line must read
   as none of them; then the battle box's lines, which the dark ink must not
   see. *)
let dialog_lines =
  [
    "Okay, everything's in order.";
    "CELIO: Kosmos, how have things";
    "been for you?";
    "I'm changing it so it can handle";
    "trades over long distances.";
    "When I get finished, you'll be";
    "trading for exotic POKéMON from";
    "For the link to work, the Machine";
    "needs a special gemstone.";
    "I was trying to find the gem";
    "even while I was studying.";
    "There is already a saved file.";
    "Is it okay to overwrite it?";
    "I went and collected more POKéMON,";
    "and faster, too.";
    "Kosmos's POKéDEX was upgraded!";
    "GREEN: Gramps, calm down.";
    "Don't get so excited.";
    "Kosmos used the";
    "SUPER REPEL.";
    "Kosmos delivered OAK'S PARCEL.";
    "It is evidence of your mastery as";
    "a POKéMON TRAINER.";
    "SAVING…";
    "DON'T TURN OFF THE POWER.";
    "BLASTOISE's SP. ATK";
    "rose!";
    "LEAGUE CHAMPION!";
    "CONGRATULATIONS!";
    "Would you like to CUT it?";
    "RATTATA used CUT!";
    "Entered the purified and protected";
    "zone.";
    "I'll make you an offer.";
    "Give a nickname to the";
    "captured ARTICUNO?";
    "Huh?";
  ]

(* The egg hatch scene's box (egg_hatch.c): light text on its blue window, on
   the overworld box's lines. *)
let hatch_lines =
  [
    "Would you like to nickname the newly";
    "hatched SQUIRTLE?";
    "SQUIRTLE hatched from the EGG!";
  ]

(* Each screen: its font, its lines, their candidates and the ink they are read
   in. *)
let screens =
  [
    ( "bag_items",
      glyphs,
      rows 6 Text_lines.bag_row,
      Item_names.in_pocket items Items @ [ "CANCEL" ],
      dark );
    ( "bag_key_items",
      glyphs,
      rows 6 Text_lines.bag_row,
      Item_names.in_pocket items Key_items @ [ "CANCEL" ],
      dark );
    ( "start_menu",
      glyphs,
      rows 7 Text_lines.start_menu_row,
      [ "POKéDEX"; "POKéMON"; "BAG"; "SAVE"; "OPTION"; "EXIT"; "RETIRE" ],
      dark );
    ("tm_case", glyphs, rows 5 Text_lines.tm_case_row, tm_moves, dark);
    ( "hm_case",
      glyphs,
      rows 5 Tm_case_lines.hm_row,
      List.filteri (fun k _ -> k >= 50) tm_moves,
      dark );
    ("summary_moves", glyphs, rows 4 Text_lines.summary_move, moves, dark);
    ( "summary_species",
      glyphs,
      [ Text_lines.summary_species ],
      species @ [ "EGG" ],
      dark );
    ( "battle_opening",
      glyphs,
      [ Text_lines.battle_message 0 ],
      List.map (fun name -> "Wild " ^ name ^ " appeared!") species,
      Line_reading.light_ink );
    ( "battle_prompt",
      glyphs,
      [ Text_lines.battle_message 1 ],
      [ "POKéMON?" ],
      Line_reading.light_ink );
    ( "bag_counts",
      small_glyphs,
      cells ~rows:7 ~cells:3 Text_lines.bag_count_digit,
      Number_reading.digits,
      dark );
    ( "item_pc",
      glyphs,
      rows 6 Item_pc_lines.row,
      Item_names.in_pocket items Items
      @ Item_names.in_pocket items Poke_balls
      @ [ "CANCEL" ],
      dark );
    ( "item_pc_counts",
      small_glyphs,
      cells ~rows:6 ~cells:3 Item_pc_lines.count_digit,
      Number_reading.digits,
      dark );
    ( "item_pc_quantity",
      small_glyphs,
      List.init 3 Item_pc_lines.quantity_digit,
      Number_reading.digits,
      dark );
    ( "mart_money",
      small_glyphs,
      List.init Mart_lines.money_max_digits Mart_lines.money_digit,
      Number_reading.digits,
      dark );
    ( "mart_quantity",
      small_glyphs,
      List.init Mart_lines.quantity_digits Mart_lines.quantity_digit,
      Number_reading.digits,
      dark );
    ( "summary_level",
      glyphs,
      List.init Summary_level.max_digits Text_lines.summary_level_digit,
      Number_reading.digits,
      Summary_level.ink );
    ( "summary_nature",
      glyphs,
      [ Summary_stats.nature_line ],
      Summary_stats.nature_candidates,
      dark );
    ( "summary_hp",
      glyphs,
      List.init 3 Summary_stats.hp_digit,
      Summary_stats.hp_candidates,
      dark );
    ( "summary_stat",
      glyphs,
      cells ~rows:5 ~cells:3 Summary_stats.stat_digit,
      Number_reading.digits,
      dark );
    ( "berry_pouch_numbers",
      small_glyphs,
      cells ~rows:7 ~cells:2 Text_lines.berry_pouch_number_digit,
      Number_reading.digits,
      dark );
    ( "pc_message",
      glyphs,
      [ Text_lines.pc_message ],
      [ "Deposit in which BOX?"; "The BOX is full."; "Please remove the MAIL." ],
      dark );
    ( "player_pc_menu",
      glyphs,
      rows 3 Item_pc_lines.menu_row,
      [
        "ITEM STORAGE";
        "MAILBOX";
        "TURN OFF";
        "WITHDRAW ITEM";
        "DEPOSIT ITEM";
        "CANCEL";
      ],
      dark );
    ( "pokedex_list",
      glyphs,
      rows Text_lines.pokedex_list_rows Text_lines.pokedex_list_name,
      List.filteri (fun i _ -> i < kanto_species) species @ [ "-----" ],
      dark );
    ( "pokedex_numbers",
      small_glyphs,
      cells ~rows:Text_lines.pokedex_list_rows ~cells:3
        Text_lines.pokedex_list_number_digit,
      Number_reading.digits,
      dark );
    ( "member_menu",
      glyphs,
      rows Member_menu_lines.max_rows Member_menu_lines.row,
      member_menu_names,
      dark );
    ( "naming_entry",
      glyphs,
      List.init 8 (Text_lines.naming_entry_cell ~max_chars:8),
      Naming_keyboard.charset,
      dark );
    ( "card_numbers",
      glyphs,
      List.init 6 Text_lines.trainer_card_money_digit
      @ List.init 3 Text_lines.trainer_card_dex_digit,
      Number_reading.digits,
      dark );
  ]

let write_file path data =
  Out_channel.with_open_bin path (fun oc -> output_string oc data)

(* The candidates the line can draw (a long name may not fit), each template
   named by the line and the candidate's hash: a screen may draw several
   candidates on lines of one id (the mail field's). *)
let line_probes dir screen glyphs ink line candidates =
  let sub = Filename.concat dir screen in
  if not (Sys.file_exists sub) then Sys.mkdir sub 0o755;
  List.filter_map
    (fun text ->
      match Line_reading.template ~ink glyphs line text with
      | Error _ -> None
      | Ok png ->
          let name =
            Printf.sprintf "%s/%s.%x.png" screen line.Text_lines.id
              (Hashtbl.hash text)
          in
          write_file (Filename.concat dir name) png;
          Some (Line_reading.probe ~ink line text ~template:name))
    candidates

(* The mail editor's field 1: each candidate on its own line. *)
let mail_candidates = [ "ABRA"; Mail_fields.unknown_word; Mail_fields.blank ]

let mail_probes dir screen =
  List.concat_map
    (fun text ->
      match Mail_fields.line glyphs text with
      | Ok line -> line_probes dir screen glyphs dark line [ text ]
      | Error why -> failwith why)
    mail_candidates

(* The message box: each candidate on its own line, on both lines. *)
let dialog_probes ?(ink = dark) ?(candidates = dialog_lines) dir screen =
  List.concat_map
    (fun i ->
      List.concat_map
        (fun text ->
          match Dialog_lines.line glyphs i text with
          | Ok line -> line_probes dir screen glyphs ink line [ text ]
          | Error why -> failwith why)
        candidates)
    (List.init Dialog_lines.lines Fun.id)

(* The box title: each candidate on its own line, centred as the game
   centres it, matched by its dark outline. The default names first (the
   Switch's captures show Boxes 1-14 so named). *)
let box_title_candidates =
  List.init 14 (fun i -> Printf.sprintf "BOX%d" (i + 1))
  @ [ "Az!…'.,9"; "”‘' A a." ]
  (* The bag-prep code's names (docs/design/frlg/FRLG-ACE-Execution.md), each
     item's Boxes 5-8 among them: a name must read as itself, not as a near
     one. *)
  @ [
      "xFUnDRRn";
      "……o/E!n";
      "EE …l‘";
      "E♀BRm";
      "'BRm";
      " FoHIoor";
      "xn";
      "A";
      "G……o";
      "Q……o";
      "J……o";
      "L……o";
      "K……o";
      "EEEJD!n";
      "EEEND!n";
      "EEEOD!n";
      "EEIB!n";
      "EI/!n";
    ]

let box_title_probes dir screen =
  let sub = Filename.concat dir screen in
  if not (Sys.file_exists sub) then Sys.mkdir sub 0o755;
  List.filter_map
    (fun text ->
      match Box_title.template glyphs text with
      | Error _ -> None
      | Ok (line, png) ->
          let name =
            Printf.sprintf "%s/%s.%x.png" screen line.Text_lines.id
              (Hashtbl.hash text)
          in
          write_file (Filename.concat dir name) png;
          Some (Box_title.probe_of line text ~template:name))
    box_title_candidates

let write_spec dir screen probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  write_file
    (Filename.concat dir (screen ^ ".json"))
    (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))

let write_screen dir (screen, glyphs, lines, candidates, ink) =
  write_spec dir screen
    (List.concat_map
       (fun line -> line_probes dir screen glyphs ink line candidates)
       lines)

let () =
  let dir = Sys.argv.(1) in
  List.iter (write_screen dir) screens;
  let mail = "mail_editor" in
  write_spec dir mail (mail_probes dir mail);
  let dialog = "dialog" in
  write_spec dir dialog (dialog_probes dir dialog);
  let hatch = "hatch_message" in
  write_spec dir hatch
    (dialog_probes ~ink:Line_reading.light_ink ~candidates:hatch_lines dir hatch);
  let title = "box_title" in
  write_spec dir title (box_title_probes dir title);
  write_spec dir "summary_gender" Summary_stats.gender_probes
