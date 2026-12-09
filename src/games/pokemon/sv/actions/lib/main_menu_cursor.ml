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

type game_steps = {
  read_place : unit -> place option;
  press : Wire.button -> unit;
  settle : unit -> unit;
}

let max_moves = 20
let settle_ms = 1_000

let read_menu_place ~open_ms () =
  wait_until ~timeout_ms:open_ms (fun () ->
      Option.bind (read_frame ()) read_place)

let menu_game_steps ~open_ms ~cooldown_ms =
  {
    read_place = read_menu_place ~open_ms;
    press = press ~cooldown_ms;
    settle = (fun () -> wait_ms settle_ms);
  }

let not_reached name =
  Error
    (Printf.sprintf "the main menu's cursor is not on %s after %d moves." name
       max_moves)

(* [reached]: the last read was at the target, and the settle since. *)
let rec to_place steps ~name target ~moves ~reached =
  match steps.read_place () with
  | None -> Error "the main menu's cursor is not read."
  | Some at when at = target && reached -> Ok ()
  | Some at when at = target ->
      steps.settle ();
      to_place steps ~name target ~moves ~reached:true
  | Some _ when moves >= max_moves -> not_reached name
  | Some at ->
      Option.iter steps.press (step ~at ~target);
      to_place steps ~name target ~moves:(moves + 1) ~reached:false

let lead_card_with steps =
  to_place steps ~name:"the lead's card" lead_card ~moves:0 ~reached:false

let to_lead_card ~open_ms ~cooldown_ms =
  lead_card_with (menu_game_steps ~open_ms ~cooldown_ms)
