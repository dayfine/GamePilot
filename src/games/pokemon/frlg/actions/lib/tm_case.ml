(* Rows are read by their text (Line_reading on Text_lines.tm_case_row, and
   an HM's line 13 pixels right of it, from pokefirered's font widths). There
   is no reader of the case's cursor: the list is held UP to its top, the
   item's row found by reading the rows down, and the cursor tapped there;
   from the list's fourth row on, the row under the cursor is read back. The
   fork's lab teach step (TeachScreenReader, frlg/check-levels) reads the
   cursor's arrow instead. *)

open Frlg_readers
module M = Menu_input
module Text = Frlg_text

let ( let* ) = Result.bind
let case_slug = "tm-case"
let open_row = 0
let shown_rows = 5
let scroll_row = 3
let tm_count = 50
let max_list_rows = 60

(* pokefirered tm_case.c [GetTMNumberAndMoveString]: an HM's number starts
   at CLEAR_TO 18 and has one digit, so its name starts 13 pixels right of a
   TM's (small font: "No" 8, CLEAR 1, a digit 5, the space 5; the same sum
   puts a TM's at the measured x 112). Not yet seen on a capture. *)
let hm_shift = 13

let hm_case_row row : Text.Text_lines.t =
  let tm = Text.Text_lines.tm_case_row row in
  {
    tm with
    id = Printf.sprintf "hm_case.%d" row;
    left = tm.left + hm_shift;
    width = tm.width - hm_shift;
  }

(* The TM case's rows: a TM's name on {!Text.Text_lines.tm_case_row}, an
   HM's on {!hm_case_row}; each line with its own names as candidates. CLOSE
   matches neither. *)
let tm_names () =
  List.filteri
    (fun i _ -> i < tm_count)
    (Text.Tm_moves.names (Text_data.tm_moves ()))

let hm_names () =
  List.filteri
    (fun i _ -> i >= tm_count)
    (Text.Tm_moves.names (Text_data.tm_moves ()))

let lines row =
  [
    (Text.Text_lines.tm_case_row row, tm_names ());
    (hm_case_row row, hm_names ());
  ]

let line_probes acc (line, names) =
  let* probes = acc in
  Result.map (List.append probes)
    (Text.Line_reading.probes (Text_data.glyphs ()) line names)

let row_probes row = List.fold_left line_probes (Ok []) (lines row)

let probes () =
  Result.map_error
    (Pokemon_engine.Failure.cause ~repeats:true "no_text_data")
    (row_probes 0)

let picked m (line, names) =
  match Text.Line_reading.pick line names m with
  | Read { text; _ } -> Some text
  | No_match _ -> None

let row_name row m = List.find_map (picked m) (lines row)
let shown m = Option.is_some (row_name 0 m)

let read_row row =
  let read (line, names) =
    match Text.Line_reading.read (Text_data.glyphs ()) line names with
    | Ok (Read { text; _ }) -> Some text
    | Ok (No_match _) | Error _ -> None
  in
  List.find_map read (lines row)

(* pokefirered tm_case.c: OPEN on TM CASE's menu fades to the list. *)
let open_timeout_ms = 5000

let open_case () =
  Bag_items.item_action case_slug open_row;
  ignore
    (M.await_screen ~timeout_ms:open_timeout_ms ~code:"no_tm_case" "the TM case"
       shown)

(* The list opens where it was left (tm_case.c keeps its scroll and row) and
   does not wrap; list_menu.c moves on held keys (newAndRepeatedKeys: 40
   frames, then one row every 5), so UP held this long passes the case's 58
   TMs and HMs to its top. *)
let top_hold_ms = 6000

let to_top () =
  ignore
    (Effects.submit
       [ M.hold ~hold_ms:top_hold_ms ~cooldown_ms:M.tap_release_ms Wire.Up ])

(* As the bag's list (list_menu.c): going down the cursor stops on the
   window's fourth row and the list moves under it. *)
let taps_to_reveal k =
  if k < shown_rows then 0 else k - (shown_rows - 1) + scroll_row

type found = Found of int | Absent

(* Rows from list row [k] on, each first shown on the screen's bottom row
   once the list scrolls, until the name or a row that reads no name (CLOSE,
   or past the list's end). *)
let rec find_from name k =
  let taps = taps_to_reveal k in
  M.taps Wire.Down (taps - taps_to_reveal (k - 1));
  let row = if taps > 0 then shown_rows - 1 else k in
  match read_row row with
  | Some text when text = name -> Found k
  | Some _ when k < max_list_rows -> find_from name (k + 1)
  | Some _ | None -> Absent

(* A TM or HM is never the last row (CLOSE is): from the fourth list row on,
   it shows on the window's fourth row under the cursor. *)
let confirm name k =
  match read_row (min k scroll_row) with
  | Some text when text = name -> ()
  | _ -> M.fail "not_selected" (name ^ " did not come under the cursor")

let select name =
  to_top ();
  match find_from name 0 with
  | Found k ->
      M.taps Wire.Down (k - taps_to_reveal k);
      confirm name k
  | Absent -> M.fail "not_in_case" (name ^ " is not in the TM case")

(* A on the row opens USE/GIVE/EXIT on USE (tm_case.c
   [Task_SelectedTMHM_Field]); A on USE fades to the party, "Teach which
   POKéMON?". An A sooner than the bag's item menu takes one is dropped. *)
let menu_input_ms = 500
let party_timeout_ms = 5000

let use_selected () =
  M.press ~cooldown_ms:menu_input_ms Wire.A;
  M.press Wire.A;
  ignore
    (M.await_screen ~timeout_ms:party_timeout_ms ~code:"no_party"
       "the party to teach" Party_menu.party_menu)

(* The TM's scene (pokefirered pokemon_special_anim.c) waits for A on some
   pages ("Machine set!", "Poof!") and is cancelled by B before it is learned:
   A only, until the TM case is back. An A as the case shows opens a TM's
   menu, which {!close} leaves. *)
let scene_look_ms = 1000
let max_scene_presses = 40

let rec through_scene_from presses =
  match Effects.await ~timeout_ms:scene_look_ms shown with
  | Holds _ -> ()
  | Timeout when presses < max_scene_presses ->
      M.press Wire.A;
      through_scene_from (presses + 1)
  | Timeout -> M.fail "teach_scene" "the TM case did not come back"

let through_scene () = through_scene_from 0

(* B leaves a TM's menu, then the case, which fades to the bag (item_use.c
   [InitTMCase]'s CB2_BagMenuFromStartMenu), then the bag. *)
let case_or_bag m = shown m || Bag_screen.bag_open m

let close ~log () =
  M.close_through_fades "the TM case" case_or_bag;
  M.settle_back ~label:"teach" ~log
