(* Party card k sits beside the grid's row k (rows 0 to 4); card 5 is below
   them, reached from card 4. Right from a card lands on its row's first slot,
   Left from a first slot on its row's card. Every press is read after, so a
   dropped press is pressed again and a landing elsewhere planned from. Toward
   a slot the cursor goes into the grid at once and across before up or down:
   a deposit fills the top row from its left, so a Pokémon carried along the
   row below never passes over one already put down, which hides the
   highlight. *)

type place = Sv_readers.Box_screen.place

let last_row = Sv_readers.Box_screen.rows - 1
let toward ~from ~target = if target < from then Wire.Up else Wire.Down

(* Toward a card: rows first (row 4 for card 5), then Left. Toward a slot:
   into the grid, across, then up or down. *)
let from_party k (target : place) =
  match target with Party j -> toward ~from:k ~target:j | Cell _ -> Wire.Right

let from_cell row col (target : place) =
  match target with
  | Party j when row <> min j last_row ->
      toward ~from:row ~target:(min j last_row)
  | Party _ -> Wire.Left
  | Cell b when b.col <> col -> if b.col < col then Wire.Left else Wire.Right
  | Cell b -> toward ~from:row ~target:b.row

let step ~(at : place) ~target =
  if at = target then None
  else
    match at with
    | Party k -> Some (from_party k target)
    | Cell { row; col } -> Some (from_cell row col target)

type game_steps = {
  read_cursor : unit -> place option;
  press : Wire.button -> unit;
}

let max_presses = 30

let rec move_from steps target ~presses =
  match steps.read_cursor () with
  | None -> Error "the box screen's cursor is not read."
  | Some at when at = target -> Ok ()
  | Some _ when presses >= max_presses ->
      Error
        (Printf.sprintf "the box screen's cursor is not on %s after %d presses."
           (Sv_readers.Box_screen.place_to_string target)
           max_presses)
  | Some at ->
      Option.iter steps.press (step ~at ~target);
      move_from steps target ~presses:(presses + 1)

let move steps target = move_from steps target ~presses:0
