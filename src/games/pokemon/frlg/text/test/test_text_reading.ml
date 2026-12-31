(* The text reader on real screenshots. The fixtures are the daemon's
   [probe_images] output for the specs write_text_probe_spec.exe writes (one
   per screen), over the images images.map names, each line trimmed to its best
   candidates; CommandLineTests images stay in that repo. Image paths start
   with their source: switch_clt (the fork's CommandLineTests/PokemonFRLG), switch_lab
   (Switch captures under readers/test/images/<theme>/switch) and mgba (mGBA
   frames under readers/test/images/<theme>/mgba). regen_fixtures.sh makes
   them again. *)

open Frlg_text

let screens =
  [
    "bag_items";
    "bag_key_items";
    "tm_case";
    "hm_case";
    "relearner_list";
    "summary_moves";
    "member_menu";
    "battle_opening";
    "battle_prompt";
    "bag_counts";
    "berry_pouch_numbers";
    "summary_level";
    "mail_editor";
    "start_menu";
    "card_numbers";
    "pokedex_list";
    "pokedex_numbers";
    "pc_message";
    "dialog";
    "hatch_message";
    "player_pc_menu";
    "naming_entry";
    "box_title";
    "item_pc";
    "item_pc_counts";
    "item_pc_quantity";
    "mart_money";
    "mart_quantity";
  ]

let glyphs =
  match Repo_io.Repo_files.locate Data_files.glyph_table with
  | Some path -> Result.get_ok (Glyph_table.load path)
  | None -> failwith "glyph table not found"

(* The mail editor's field: each candidate on a line of its own width. *)
let mail_field = "mail_field.1"

(* A line and the score its reader allows: small-font digits and the summary's
   level have their own. *)
let line_of_id id =
  let normal line = (line, Line_reading.max_score)
  and small line = (line, Number_reading.small_max_score) in
  match String.split_on_char '.' id with
  | [ "bag"; i ] -> normal (Text_lines.bag_row (int_of_string i))
  | [ "start_menu_name"; i ] ->
      normal (Text_lines.start_menu_row (int_of_string i))
  | [ "member_menu_name"; k ] ->
      normal (Member_menu_lines.row (int_of_string k))
  | [ "tm_case"; i ] -> normal (Text_lines.tm_case_row (int_of_string i))
  | [ "hm_case"; i ] ->
      normal { (Text_lines.tm_case_row (int_of_string i)) with id }
  | [ "summary_move"; i ] -> normal (Text_lines.summary_move (int_of_string i))
  | [ "relearner"; i ] -> normal (Relearner_lines.row (int_of_string i))
  | [ "battle_message"; i ] ->
      normal (Text_lines.battle_message (int_of_string i))
  | [ "bag_count"; row; k ] ->
      small (Text_lines.bag_count_digit (int_of_string row) (int_of_string k))
  | [ "pouch_number"; row; k ] ->
      small
        (Text_lines.berry_pouch_number_digit (int_of_string row)
           (int_of_string k))
  | [ "card_money"; k ] ->
      normal (Text_lines.trainer_card_money_digit (int_of_string k))
  | [ "card_dex"; k ] ->
      normal (Text_lines.trainer_card_dex_digit (int_of_string k))
  | [ "card_tid"; k ] ->
      ( Trainer_card_lines.tid_digit (int_of_string k),
        Trainer_card_lines.tid_max_score )
  | [ "pc_message" ] -> normal Text_lines.pc_message
  | [ "player_pc_menu"; i ] -> normal (Item_pc_lines.menu_row (int_of_string i))
  | [ "item_pc"; i ] -> normal (Item_pc_lines.row (int_of_string i))
  | [ "item_pc_count"; row; k ] ->
      small (Item_pc_lines.count_digit (int_of_string row) (int_of_string k))
  | [ "item_pc_quantity"; k ] ->
      small (Item_pc_lines.quantity_digit (int_of_string k))
  | [ "mart_money"; k ] -> small (Mart_lines.money_digit (int_of_string k))
  | [ "mart_quantity"; k ] ->
      ( Mart_lines.quantity_digit (int_of_string k),
        Mart_lines.quantity_max_score )
  | [ "naming_entry"; i ] ->
      normal (Text_lines.naming_entry_cell ~max_chars:8 (int_of_string i))
  | [ "pokedex_name"; row ] ->
      normal (Text_lines.pokedex_list_name (int_of_string row))
  | [ "pokedex_number"; row; k ] ->
      small
        (Text_lines.pokedex_list_number_digit (int_of_string row)
           (int_of_string k))
  | [ "summary_level"; k ] ->
      (Text_lines.summary_level_digit (int_of_string k), Summary_level.max_score)
  | _ -> failwith ("line id " ^ id)

type expectation = {
  image : string;
  line : string;
  shows : string;
  reads : string;  (** what the reader says: [shows] unless a known miss *)
}

let expectation_of_line s =
  match String.split_on_char '|' s with
  | [ image; line; shows ] -> { image; line; shows; reads = shows }
  | [ image; line; shows; reads; _why ] -> { image; line; shows; reads }
  | _ -> failwith ("expected.txt line " ^ s)

let expectations =
  In_channel.with_open_bin "fixtures/expected.txt" In_channel.input_all
  |> String.split_on_char '\n'
  |> List.filter (fun s -> s <> "" && s.[0] <> '#')
  |> List.map expectation_of_line

let frames =
  List.concat_map
    (fun screen ->
      Image_probe_fixtures.read_image_probes
        ("fixtures/" ^ screen ^ ".probes.jsonl"))
    screens

let dialog_prefix = "dialog."
let is_dialog e = String.starts_with ~prefix:dialog_prefix e.line

let dialog_line e =
  let n = String.length dialog_prefix in
  int_of_string (String.sub e.line n (String.length e.line - n))

(* The candidates are the line's probes in the frame: the spec drew them. An
   image probed for several screens has their probes together. *)
let frame_of (e : expectation) =
  let probes =
    List.concat_map
      (fun (image, probes) -> if image = e.image then probes else [])
      frames
  in
  let prefix = e.line ^ "/" in
  let candidates =
    List.filter_map
      (fun (id, _) ->
        if String.starts_with ~prefix id then
          Some
            (String.sub id (String.length prefix)
               (String.length id - String.length prefix))
        else None)
      probes
  in
  (candidates, ({ seq = 0; t_ms = 0.; probes } : Effects.measurements))

let picked (e : expectation) =
  let candidates, m = frame_of e in
  if e.line = mail_field then Mail_fields.pick glyphs candidates m
  else if is_dialog e then Dialog_lines.pick glyphs (dialog_line e) candidates m
  else if e.line = "pc_box_title" then Box_title.pick glyphs candidates m
  else if String.starts_with ~prefix:"naming_entry." e.line then
    let line, max_score = line_of_id e.line in
    Line_reading.pick_preferring ~max_score line
      (List.filter (fun c -> c <> " ") candidates)
      ~fallback:[ " " ] m
  else
    let line, max_score = line_of_id e.line in
    Line_reading.pick ~max_score line candidates m

let reading e =
  match picked e with Read { text; _ } -> text | No_match _ -> "-"

(* The message box's headroom: the weakest score of a line read right
   against the strongest of a candidate the line does not show (known misses
   aside). *)
let score_of : Line_reading.reading -> float = function
  | Read { score; _ } | No_match { score; _ } -> score

let print_dialog_headroom () =
  let dialog =
    List.filter (fun e -> is_dialog e && e.reads = e.shows) expectations
  in
  let right =
    List.filter_map
      (fun e -> if e.shows = "-" then None else Some (score_of (picked e)))
      dialog
  and wrong =
    List.map
      (fun e ->
        let candidates, m = frame_of e in
        score_of
          (Dialog_lines.pick glyphs (dialog_line e)
             (List.filter (fun c -> c <> e.shows) candidates)
             m))
      dialog
  in
  Printf.printf
    "dialog: right reads score %.4f at most, a candidate the line does not \
     show %.4f at least (max_score %.4f)\n"
    (List.fold_left Float.max 0. right)
    (List.fold_left Float.min Float.infinity wrong)
    Dialog_lines.max_score

let print_card_tid_headroom () =
  let tid =
    List.filter
      (fun e ->
        String.starts_with ~prefix:"card_tid." e.line && e.reads = e.shows)
      expectations
  in
  let right =
    List.filter_map
      (fun e -> if e.shows = "-" then None else Some (score_of (picked e)))
      tid
  and wrong =
    List.map
      (fun e ->
        let line, max_score = line_of_id e.line in
        let candidates, m = frame_of e in
        score_of
          (Line_reading.pick ~max_score line
             (List.filter (fun c -> c <> e.shows) candidates)
             m))
      tid
  in
  Printf.printf
    "card_tid: right reads score %.4f at most, a wrong digit or non-card frame \
     %.4f at least (max_score %.4f)\n"
    (List.fold_left Float.max 0. right)
    (List.fold_left Float.min Float.infinity wrong)
    Trainer_card_lines.tid_max_score

let source image = List.hd (String.split_on_char '/' image)

let print_accuracy () =
  let sources =
    List.sort_uniq compare (List.map (fun e -> source e.image) expectations)
  in
  List.iter
    (fun s ->
      let mine = List.filter (fun e -> source e.image = s) expectations in
      let right = List.filter (fun e -> reading e = e.shows) mine in
      Printf.printf "%s: %d/%d lines read right\n" s (List.length right)
        (List.length mine))
    sources

let () =
  print_accuracy ();
  print_dialog_headroom ();
  print_card_tid_headroom ();
  Table_test.run "text_reading"
    (List.map
       (fun e ->
         {
           Table_test.name = e.image ^ " " ^ e.line;
           input = (fun () -> reading e);
           expectation = e.reads;
         })
       expectations)
