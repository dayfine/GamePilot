module M = Menu_input
module Text = Frlg_text

type item = { name : string; row : int; values : string list; target : string }

let text_speed =
  {
    name = "TEXT SPEED";
    row = 0;
    values = [ "SLOW"; "MID"; "FAST" ];
    target = "FAST";
  }

let battle_scene =
  { name = "BATTLE SCENE"; row = 1; values = [ "ON"; "OFF" ]; target = "OFF" }

let battle_style =
  {
    name = "BATTLE STYLE";
    row = 2;
    values = [ "SHIFT"; "SET" ];
    target = "SET";
  }

let targets = [ text_speed; battle_scene; battle_style ]

(* The values print from x 130 and y 2 + 13 * row of the menu's window at
   (16, 56) (pokefirered option_menu.c; the fork's OptionMenuReader), each
   cleared 70 wide. *)
let value_left = 146
let first_value_top = 58
let row_pitch = 13
let value_indent = 2
let value_width = 72

let value_line row : Text.Text_lines.t =
  {
    id = Printf.sprintf "option_value.%d" row;
    left = value_left;
    indent = value_indent;
    glyph_top = first_value_top + (row_pitch * row);
    width = value_width;
  }

let read_tries = 3
let reread_ms = 500
let tap_ms = 400
let close_ms = 1500
let menu_open_ms = 1500

let right_presses values ~current ~target =
  let index v = List.find_index (String.equal v) values in
  match (index current, index target) with
  | Some from, Some to_ ->
      let count = List.length values in
      Some ((to_ + count - from) mod count)
  | _ -> None

let read_once item =
  match
    Text.Line_reading.read ~ink:Text.Line_reading.option_value_ink
      (Text_data.glyphs ()) (value_line item.row) item.values
  with
  | Ok (Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

(* The item's value, read up to 3 times while the menu may still be fading in
   or redrawing. *)
let rec read_value ?(tries = read_tries) item =
  match read_once item with
  | Some v -> Some v
  | None when tries <= 1 -> None
  | None ->
      Switch.Switch_presses.wait reread_ms;
      read_value ~tries:(tries - 1) item

let tap button = M.press ~cooldown_ms:tap_ms button

let check_set item ~current presses =
  let now = Option.value (read_value item) ~default:"" in
  if now <> item.target then
    M.fail "options_not_set"
      (Printf.sprintf "%s reads %S after %d RIGHT from %s, not %s" item.name now
         presses current item.target)

let press_right ~log item ~current presses =
  log
    (Printf.sprintf "Options: %s is %s, %d RIGHT to %s." item.name current
       presses item.target);
  for _ = 1 to presses do
    tap Wire.Right
  done;
  check_set item ~current presses

(* With the cursor on the item's row: RIGHT until it shows the target. *)
let set_option ~log item =
  let current = Option.value (read_value item) ~default:"" in
  match right_presses item.values ~current ~target:item.target with
  | None ->
      M.fail "options_unread"
        (Printf.sprintf "can't read %s (read %S)" item.name current)
  | Some presses -> press_right ~log item ~current presses

let open_option_menu () =
  Menu_cursor.open_start_menu ();
  match Start_menu_names.row_of "OPTION" (Start_menu_names.read_rows ()) with
  | Some row ->
      Menu_cursor.choose ~code:"no_start_menu" Menu_cursor.start_menu row
        ~taken:Menu_cursor.start_menu_taken;
      Switch.Switch_presses.wait menu_open_ms
  | None ->
      M.close "the Start menu" Frlg_readers.Start_menu.start_menu_open;
      M.fail ~repeats:true "options_not_on_menu"
        "no OPTION row on the Start menu"

(* In row order. The cursor opens on TEXT SPEED and DOWN moves it a row. Were
   it on another row, the presses would change that row instead, and the read
   after them fails. *)
let body ~log () =
  log "Options: text speed FAST, battle scene OFF, battle style SET.";
  open_option_menu ();
  ignore
    (List.fold_left
       (fun cursor item ->
         for _ = cursor + 1 to item.row do
           tap Wire.Down
         done;
         set_option ~log item;
         item.row)
       0 targets
      : int);
  M.press ~cooldown_ms:close_ms Wire.B;
  Overworld_return.mash_until_overworld ~log ()

let set ~log () = M.run (body ~log)
