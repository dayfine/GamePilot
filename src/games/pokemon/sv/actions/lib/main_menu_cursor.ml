open Battle_press

type side = Left | Right
type place = { side : side; row : int }

let lead_card = { side = Left; row = 0 }
let left_rows = 7
let right_rows = 6
let half_turn = 4

let step ~at ~target =
  if at = target then None
  else if at.side <> target.side then
    Some (match at.side with Left -> Wire.Right | Right -> Wire.Left)
  else
    let rows =
      match target.side with Left -> left_rows | Right -> right_rows
    in
    let diff = (rows + at.row - target.row) mod rows in
    Some (if diff < half_turn then Wire.Up else Wire.Down)

(* The list's row is not read here: off the target's side only the side
   counts. *)
let read_place m =
  if not (Sv_readers.Menu_highlight.shown m) then None
  else
    match Sv_readers.Main_menu.party_cursor m with
    | Some row -> Some { side = Left; row }
    | None -> Some { side = Right; row = 0 }

let max_moves = 20
let settle_ms = 1_000

let to_lead_card ~open_ms ~cooldown_ms =
  let read () =
    wait_until ~timeout_ms:open_ms (fun () ->
        Option.bind (read_frame ()) read_place)
  in
  let rec go ~moves ~reached =
    match read () with
    | None -> Error "the main menu's cursor is not read."
    | Some at when at = lead_card && reached -> Ok ()
    | Some at when at = lead_card ->
        wait_ms settle_ms;
        go ~moves ~reached:true
    | Some _ when moves >= max_moves ->
        Error "the main menu's cursor is not on the lead's card after 20 moves."
    | Some at ->
        Option.iter (press ~cooldown_ms) (step ~at ~target:lead_card);
        go ~moves:(moves + 1) ~reached:false
  in
  go ~moves:0 ~reached:false
