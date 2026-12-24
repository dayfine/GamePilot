let shown_rows = 6
let scroll_row = 3
let max_list_rows = 60
let cancel = "CANCEL"
let max_rereads = 8

type game_steps = {
  read_row : int -> string option;
  tap_down : int -> unit;
  wait_reread : unit -> unit;
}

type found = Found of { index : int; row : int } | Absent | Unread

let taps_to_reveal k =
  if k < shown_rows then 0 else k - (shown_rows - 1) + scroll_row

(* A picture can come from before the scroll, the row still showing the item
   above: counted as the next row, it would hide the one that follows. No name
   is twice in a pocket, so the same name is that old picture; still the same
   after the re-reads, the tap was lost. *)
let rec read_scrolled steps ~above rereads =
  match steps.read_row (shown_rows - 1) with
  | (None | Some _) as text when rereads > 0 && (text = None || text = above) ->
      steps.wait_reread ();
      read_scrolled steps ~above (rereads - 1)
  | text -> text

let rec find_from steps name ~above k =
  let taps = taps_to_reveal k in
  let row = if taps > 0 then shown_rows - 1 else k in
  let text =
    if taps = 0 then steps.read_row row
    else (
      steps.tap_down (taps - taps_to_reveal (k - 1));
      read_scrolled steps ~above max_rereads)
  in
  match text with
  | Some text when text = name -> Found { index = k; row }
  | Some text when text = cancel -> Absent
  | Some _ when k < max_list_rows -> find_from steps name ~above:text (k + 1)
  | Some _ | None -> Unread

let find steps name = find_from steps name ~above:None 0
