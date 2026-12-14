(* The FRLG readers [gamepilot ctl read frlg_NAME] runs once on the current frame:
   the screen readers (games/pokemon/frlg/readers) and the text readers the actions
   use (Start_menu_names, Party_species, Summary_moves), each subscribed for
   one frame and printed as [field: value] lines. Nothing here presses a
   button. *)

module R = Frlg_readers
module A = Frlg_actions

type reader = Ctl_script.reader = {
  name : string;
  doc : string;
  read : picture:Wire.box -> (string * string) list;
}

let no_frame = [ ("frame", "none from the daemon") ]

(* The reader's probes for one frame, then [f] on it; [None] when the daemon
   has no frame yet. *)
let on_frame probes f =
  Effects.with_probes probes (fun () -> Option.map f (Effects.read ()))

let yes_no = function true -> "yes" | false -> "no"
let opt f = function Some v -> f v | None -> "none"
let names rows = String.concat " | " (List.map (Option.value ~default:"-") rows)

let start_menu () =
  match
    on_frame R.Start_menu.probes (fun m ->
        (R.Start_menu.start_menu_open m, R.Start_menu.cursor_row m))
  with
  | None -> no_frame
  | Some (shown, row) ->
      [ ("open", yes_no shown); ("cursor_row", opt string_of_int row) ]
      @
      if shown then [ ("rows", names (A.Start_menu_names.read_rows ())) ]
      else []

let yes_no_cursor = opt (function true -> "YES" | false -> "NO")

(* A reader made of fields, each a function of one frame. *)
let fields probes table () =
  match
    on_frame probes (fun m -> List.map (fun (field, f) -> (field, f m)) table)
  with
  | Some pairs -> pairs
  | None -> no_frame

let flag f m = yes_no (f m)

let dialog =
  fields
    (R.Dialog.probes @ R.Dialog.yes_no_probes)
    [
      ("text_box", flag R.Dialog.dialog_up);
      ("advance_arrow", flag R.Dialog.advance_arrow);
      ("yes_no_box", flag R.Dialog.selection_dialog);
      ("yes_no_cursor", fun m -> yes_no_cursor (R.Dialog.yes_no_cursor m));
    ]

let layout_name = function
  | R.Party_menu.Single -> "single"
  | R.Party_menu.Double -> "double"

let marks m =
  let mark i = R.Party_menu.mark_name (R.Party_menu.mark m (i + 1)) in
  String.concat " " (List.init (R.Party_menu.members m) mark)

let party_menu =
  fields R.Party_menu.probes
    [
      ("open", flag R.Party_menu.party_menu);
      ("layout", fun m -> opt layout_name (R.Party_menu.layout m));
      ("members", fun m -> string_of_int (R.Party_menu.members m));
      ( "selected_slot",
        fun m -> opt string_of_int (R.Party_menu.selected_slot m) );
      ("marks", marks);
    ]

let info_page = 1
let skills_page = 2

let gender_name = function
  | Frlg_text.Summary_stats.Male -> "male"
  | Female -> "female"
  | Genderless -> "genderless"

let nature_name n = List.nth_opt Frlg_text.Summary_stats.nature_candidates n

(* Page 1's level, nature and gender, as the RNG miss search reads them. *)
let info_fields () =
  let glyphs = A.Text_data.glyphs () in
  let module S = Frlg_text.Summary_stats in
  [
    ("level", opt string_of_int (S.read_level glyphs));
    ("nature", opt Fun.id (Option.bind (S.read_nature glyphs) nature_name));
    ("gender", opt gender_name (S.read_gender ()));
  ]

let stats_text (s : Frlg_text.Summary_stats.stats) =
  Printf.sprintf "%d/%d/%d/%d/%d/%d" s.hp s.atk s.def s.spa s.spd s.spe

let skills_fields () =
  let stats = Frlg_text.Summary_stats.read_stats (A.Text_data.glyphs ()) in
  [ ("stats", opt stats_text stats) ]

let summary_text = function
  | Some p when p = info_page ->
      ("species", opt Fun.id (A.Party_species.read_shown ())) :: info_fields ()
  | Some p when p = skills_page -> skills_fields ()
  | Some p when p = A.Summary_moves.moves_page ->
      [ ("moves", names (List.init 4 A.Summary_moves.read_row)) ]
  | _ -> []

let summary () =
  match on_frame R.Summary_screen.probes R.Summary_screen.page with
  | None -> no_frame
  | Some page -> ("page", opt string_of_int page) :: summary_text page

let battle =
  fields R.Battle_screen.probes
    [
      ("battle", flag R.Battle_screen.battle_shows);
      ("battle_menu", flag R.Battle_screen.battle_menu);
      ("move_menu", flag R.Battle_screen.move_menu);
      ("text_box", flag R.Battle_screen.battle_text_box);
      ("player_box", flag R.Battle_screen.player_box);
      ("foe_box", flag R.Battle_screen.foe_box);
      ("level_up_box", flag R.Battle_screen.level_up_box);
    ]

let yes_no_reader =
  fields
    (R.Battle_yes_no.probes @ R.Dialog.yes_no_probes)
    [
      ("battle_yes_no_box", flag R.Battle_yes_no.yes_no_box);
      ("move_learn", flag R.Battle_yes_no.move_learn);
      ("cursor", fun m -> yes_no_cursor (R.Dialog.yes_no_arrow m));
    ]

let load_menu =
  fields R.Load_menu.probes [ ("open", flag R.Load_menu.load_menu_open) ]

let bag =
  fields R.Bag_screen.probes
    [
      ("open", flag R.Bag_screen.bag_open);
      ("item_menu", flag R.Bag_screen.item_menu);
      ("pocket", fun m -> opt R.Bag_screen.pocket_name (R.Bag_screen.pocket m));
      ("cursor_row", fun m -> opt string_of_int (R.Bag_screen.cursor_row m));
    ]

let trainer_card =
  let module C = R.Trainer_card_front in
  fields C.probes
    [
      ("front", flag C.front_shown);
      ("read", fun m -> opt C.to_string (C.read m));
    ]

(* The GBA readers' probes are the game's own pixels: the picture is unused. *)
let on_any_picture read ~picture:_ = read ()

let all =
  [
    {
      name = "start_menu";
      doc = "open, cursor row, the rows' names";
      read = on_any_picture start_menu;
    };
    {
      name = "dialog";
      doc = "white text box, its arrow, Yes/No box and cursor";
      read = on_any_picture dialog;
    };
    {
      name = "party_menu";
      doc = "open, layout, members, selected slot, marks";
      read = on_any_picture party_menu;
    };
    {
      name = "summary";
      doc =
        "page; species, level, nature and gender on the info page, stats on \
         the skills page, moves on the moves page";
      read = on_any_picture summary;
    };
    {
      name = "battle";
      doc = "battle screen boxes and menus";
      read = on_any_picture battle;
    };
    {
      name = "yes_no";
      doc = "battle Yes/No box, move learn, cursor";
      read = on_any_picture yes_no_reader;
    };
    {
      name = "load_menu";
      doc = "the title's load menu";
      read = on_any_picture load_menu;
    };
    {
      name = "bag";
      doc = "open, item menu, pocket, cursor row";
      read = on_any_picture bag;
    };
    {
      name = "trainer_card";
      doc = "the card's front shown, its badges and stars";
      read = on_any_picture trainer_card;
    };
  ]
