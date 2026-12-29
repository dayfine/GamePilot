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

(* List row [k], scrolled to from row [k - 1], and the screen row it shows on. *)
let read_list_row steps ~above k =
  let taps = taps_to_reveal k in
  if taps = 0 then (k, steps.read_row k)
  else (
    steps.tap_down (taps - taps_to_reveal (k - 1));
    (shown_rows - 1, read_scrolled steps ~above max_rereads))

let rec find_from steps name ~above k =
  match read_list_row steps ~above k with
  | row, Some text when text = name -> Found { index = k; row }
  | _, Some text when text = cancel -> Absent
  | _, Some text when k < max_list_rows ->
      find_from steps name ~above:(Some text) (k + 1)
  | _, (Some _ | None) -> Unread

let find steps name = find_from steps name ~above:None 0

let rec names_from steps ~above ~read k =
  match read_list_row steps ~above k with
  | _, Some text when text = cancel -> Some (List.rev read)
  | _, Some text when k < max_list_rows ->
      names_from steps ~above:(Some text) ~read:(text :: read) (k + 1)
  | _, (Some _ | None) -> None

let names steps = names_from steps ~above:None ~read:[] 0
