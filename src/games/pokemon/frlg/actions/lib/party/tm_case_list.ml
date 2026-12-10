module Scroll = Frlg_menu_cursor.List_menu_scroll

type game_steps = {
  tap_down : int -> unit;
  read_row : int -> string option;
  choose : unit -> unit;
}

let window = { Scroll.shown_rows = 5; scroll_row = 3 }

(* pokefirered's TM Case holds the 8 HMs and 50 TMs, then CLOSE. *)
let max_list_rows = 59

type found = Found of { index : int; row : int } | Absent

let find steps move =
  let target = String.lowercase_ascii move in
  let rec from k =
    if k >= max_list_rows then Absent
    else (
      steps.tap_down
        (Scroll.taps_to_reveal window k - Scroll.taps_to_reveal window (k - 1));
      let row = Scroll.revealed_row window k in
      match steps.read_row row with
      | Some text when String.lowercase_ascii text = target ->
          Found { index = k; row }
      | Some _ | None -> from (k + 1))
  in
  from 0

let choose steps move =
  match find steps move with
  | Found { index; _ } ->
      steps.tap_down (Scroll.taps_onto window index);
      steps.choose ();
      Ok index
  | Absent -> Error ("TM/HM for " ^ move ^ " not found in TM Case")
