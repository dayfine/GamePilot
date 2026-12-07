open Frlg_readers
module M = Menu_input
module Text = Frlg_text

let bag_row = 2
let shown_rows = 6
let scroll_row = 3

(* The game's é is two UTF-8 bytes; a slug spells it e. *)
let e_acute = "\xc3\xa9"

let rec plain_e text =
  match Strings.Find.substring text e_acute with
  | None -> text
  | Some i ->
      plain_e
        (String.sub text 0 i ^ "e"
        ^ String.sub text (i + 2) (String.length text - i - 2))

let normalize name =
  plain_e (String.lowercase_ascii name)
  |> String.map (fun c -> if c = ' ' then '-' else c)

(* Letters and digits only: the game runs some names together where the slug
   splits them ("THUNDERSTONE", thunder-stone; "TINYMUSHROOM"), and drops or
   keeps an apostrophe or a dot ("KING'S ROCK", kings-rock). *)
let is_key_char c = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')

let match_key text =
  String.of_seq (Seq.filter is_key_char (String.to_seq (normalize text)))

let display_name names slug =
  let key = match_key slug in
  List.find_opt (fun name -> match_key name = key) names

let is_key_item slug =
  let key_items =
    Text.Item_names.in_pocket (Text_data.item_names ()) Key_items
  in
  Option.is_some (display_name key_items slug)

let pocket_of_item slug : Bag_screen.pocket =
  if String.ends_with ~suffix:"-ball" slug then Poke_balls
  else if is_key_item slug then Key_items
  else Items

(* The list scrolls as pokefirered's list_menu.c does: going down, the cursor
   stops on the window's fourth row and the list moves under it, so each tap
   past the first six rows shows one more on the bottom row. *)
let taps_to_reveal k =
  if k < shown_rows then 0 else k - (shown_rows - 1) + scroll_row

let order : Bag_screen.pocket list = [ Items; Key_items; Poke_balls ]
let index pocket = Option.get (List.find_index (fun p -> p = pocket) order)

let other_pocket p m =
  match Bag_screen.pocket m with Some q -> q <> p | None -> false

(* One pocket toward the target, then the pocket read again. *)
let pocket_turn_ms = 1000

(* A tap the bag takes before it is ready is lost: tapped again until the
   pocket changes. *)
let step_from p pocket =
  M.press_until ~max_presses:4 ~code:"no_pocket" "the next pocket"
    (if index p < index pocket then Wire.Right else Wire.Left)
    ~cooldown_ms:pocket_turn_ms (other_pocket p)

(* The arrows hide while a pocket slides in: the pocket reads once they show. *)
let pocket_shown m = Bag_screen.bag_open m && Bag_screen.pocket m <> None

let rec turn_from tries pocket =
  let m = M.await_screen ~code:"no_bag" "the bag" pocket_shown in
  match Bag_screen.pocket m with
  | Some p when p = pocket -> ()
  | Some p when tries < List.length order ->
      step_from p pocket;
      turn_from (tries + 1) pocket
  | _ -> M.fail "no_pocket" (Bag_screen.pocket_name pocket ^ " did not open")

let turn_to pocket = turn_from 0 pocket
let max_list_rows = 60

let to_top () =
  M.press_until ~max_presses:max_list_rows ~code:"no_pocket" "the list's top"
    Wire.Up ~cooldown_ms:M.tap_release_ms (fun m ->
      Bag_screen.cursor_row m = Some 0)

let pocket_top pocket =
  turn_to pocket;
  to_top ()

(* After A on BAG, before the bag is looked at: the fork's 1300 ms
   (PokemonFRLG_Navigation.cpp, the A's cooldown when it opens the bag from the
   overworld). The pocket reads while the bag still fades in, and the bag drops
   input until its fade is over: on mGBA at 1x (ace-02 verification run 9) the
   pocket read 900 ms after the A, the fade ended at 960 ms, and an A on the top
   row's item as it read was lost. A tap that comes first (a pocket turn, UP or
   DOWN) is tapped again, but the item's A is not. We count from the Start
   menu's close, which cuts the A's own cooldown, not from its release. *)
let bag_open_ms = 1300

let open_pocket_top pocket =
  Menu_cursor.open_start_menu_row bag_row;
  ignore (Effects.submit [ Wire.Wait { wait_ms = bag_open_ms } ]);
  pocket_top pocket

let text_pocket : Bag_screen.pocket -> Text.Item_names.pocket = function
  | Items -> Items
  | Key_items -> Key_items
  | Poke_balls -> Poke_balls

let cancel = "CANCEL"

let read_row candidates row =
  match
    Text.Line_reading.read (Text_data.glyphs ())
      (Text.Text_lines.bag_row row)
      candidates
  with
  | Read { text; _ } -> Some text
  | No_match _ -> None

type found = Found of { index : int; row : int } | Absent | Unread

(* Reads list rows from [k] on (the first six by their screen row, then each
   one tap further on the bottom row) until the item ([Found] with its list
   index and screen row) or the list's end ([Absent]); [Unread] for a row that did not read. *)
let rec find_from candidates name k =
  let taps = taps_to_reveal k in
  M.taps Wire.Down (taps - taps_to_reveal (k - 1));
  let row = if taps > 0 then shown_rows - 1 else k in
  match read_row candidates row with
  | Some text when text = name -> Found { index = k; row }
  | Some text when text = cancel -> Absent
  | Some _ when k < max_list_rows -> find_from candidates name (k + 1)
  | _ -> Unread

let max_count_digits = 3

let count_on_row row =
  Text.Number_reading.read_right_aligned
    ~max_score:Text.Number_reading.small_max_score
    (Text_data.small_glyphs ())
    (Text.Text_lines.bag_count_digit row)
    ~max_cells:max_count_digits

let cursor_text candidates =
  let m =
    M.await_screen ~code:"no_bag" "the bag's cursor" (fun m ->
        Option.is_some (Bag_screen.cursor_row m))
  in
  let row = Option.get (Bag_screen.cursor_row m) in
  (row, read_row candidates row)

(* DOWN until the cursor's row reads the item: the cursor stays on the
   window's fourth row while the list scrolls under it, so the name, not the
   row, says where it is. A tap the bag did not take is tapped again. *)
let tap_down_from row =
  M.taps Wire.Down 1;
  let module Steps = Frlg_menu_cursor.Cursor_steps in
  ignore
    (Effects.await ~timeout_ms:Steps.tap_timeout_ms
       (Steps.moved_from Bag_screen.cursor_row row))

let rec down_to candidates name presses =
  match cursor_text candidates with
  | _, Some text when text = name -> ()
  | row, _ when presses < max_list_rows ->
      tap_down_from row;
      down_to candidates name (presses + 1)
  | _ -> M.fail "not_in_bag" (name ^ " did not come under the cursor")

(* The pocket's names (CANCEL first) and the slug's own among them. *)
let pocket_names slug =
  let pocket = pocket_of_item slug in
  let in_pocket =
    Text.Item_names.in_pocket (Text_data.item_names ()) (text_pocket pocket)
  in
  match display_name in_pocket slug with
  | None -> M.fail ~repeats:true "unknown_item" (slug ^ " is no item name")
  | Some name -> (pocket, cancel :: in_pocket, name)

let select slug =
  let pocket, candidates, name = pocket_names slug in
  match find_from candidates name 0 with
  | Found _ -> down_to candidates name 0
  | Absent | Unread ->
      M.fail "not_in_bag" (slug ^ " is not in " ^ Bag_screen.pocket_name pocket)

(* pokefirered src/item_menu.c (the list's row print) draws no count in the
   Key Items pocket: a key item is one or none. *)
let found_count (pocket : Bag_screen.pocket) read_count =
  match pocket with Key_items -> Some 1 | Items | Poke_balls -> read_count ()

let count ~log slug =
  let pocket, candidates, name = pocket_names slug in
  open_pocket_top pocket;
  let counted =
    match find_from candidates name 0 with
    | Found { row; _ } -> found_count pocket (fun () -> count_on_row row)
    | Absent -> Some 0
    | Unread -> None
  in
  log
    (match counted with
    | Some n -> Printf.sprintf "Bag: %d %s." n slug
    | None -> Printf.sprintf "Bag: the count of %s did not read." slug);
  M.close "the bag" Bag_screen.bag_open;
  M.await_fade_in ~code:"not_closed" "the overworld after the bag";
  M.settle_back ~label:"bag count" ~log;
  counted

let list_row slug =
  let _, candidates, name = pocket_names slug in
  match find_from candidates name 0 with
  | Found { index; _ } -> Some index
  | Absent | Unread -> None

(* A row that reads no name (the list not drawn yet, after the mail editor) is
   no count, not "not there" (mg-06 testing run 5 read 0 so). *)
let count_in_pocket slug =
  let _, candidates, name = pocket_names slug in
  match find_from candidates name 0 with
  | Found { row; _ } -> count_on_row row
  | Absent -> Some 0
  | Unread -> None

let rec read_pocket_from candidates acc k =
  let taps = taps_to_reveal k in
  M.taps Wire.Down (taps - taps_to_reveal (k - 1));
  let row = if taps > 0 then shown_rows - 1 else k in
  match read_row candidates row with
  | Some text when text = cancel -> List.rev acc
  | Some text when k < max_list_rows ->
      read_pocket_from candidates (text :: acc) (k + 1)
  | _ -> List.rev acc

let list_open_pocket pocket =
  let in_pocket =
    Text.Item_names.in_pocket (Text_data.item_names ()) (text_pocket pocket)
  in
  read_pocket_from (cancel :: in_pocket) [] 0

(* After the item's menu shows, before its presses: an A sooner is dropped
   (mGBA, mg-04 testing run 7: USE 165 ms after it showed). Coin_case's wait,
   measured the same way. *)
let item_menu_input_ms = 500

let to_item_menu_row item row =
  ignore
    (M.await_screen ~code:"no_item_menu" ("the menu of " ^ item)
       Bag_screen.item_menu);
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = item_menu_input_ms } ]
      : Wire.batch_done);
  M.taps Wire.Down row

let choose_in_item_menu item row =
  to_item_menu_row item row;
  M.press Wire.A

let open_to_item item =
  open_pocket_top (pocket_of_item item);
  select item

let read_cursor_name_tries = 10
let max_item_menu_presses = 5

let rec read_cursor_name candidates tries =
  match cursor_text candidates with
  | _, Some text -> Some text
  | _, None when tries > 1 ->
      ignore (Effects.submit [ Wire.Wait { wait_ms = M.tap_release_ms } ]);
      read_cursor_name candidates (tries - 1)
  | _, None -> None

let confirm_selected item =
  let pocket, candidates, name = pocket_names item in
  ignore (M.await_screen ~code:"no_bag" "the bag" pocket_shown);
  match read_cursor_name candidates read_cursor_name_tries with
  | Some text when text = name -> ()
  | _ ->
      M.fail "not_in_bag" (item ^ " is not in " ^ Bag_screen.pocket_name pocket)

let use_selected item row =
  confirm_selected item;
  M.press_until ~max_presses:max_item_menu_presses ~code:"no_item_menu"
    ("the menu of " ^ item) Wire.A ~cooldown_ms:item_menu_input_ms
    Bag_screen.item_menu;
  choose_in_item_menu item row

let action_a = Wire.press ~hold_ms:M.button_hold_ms ~cooldown_ms:0 [ Wire.A ]

let item_action_press item row =
  open_to_item item;
  M.press Wire.A;
  to_item_menu_row item row;
  action_a

let item_action item row =
  ignore (Effects.submit [ item_action_press item row ] : Wire.batch_done)
