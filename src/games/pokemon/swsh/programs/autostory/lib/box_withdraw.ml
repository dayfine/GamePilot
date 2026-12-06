module Failure = Engine_run.Failure
module Screen = Box_screen

let ( let* ) = Result.bind
let party_max = 6
let repeat n button = Screen.navigate (abs n) button
let vertical n = if n >= 0 then repeat n Wire.Down else repeat n Wire.Up
let horizontal n = if n >= 0 then repeat n Wire.Right else repeat n Wire.Left

(* Where the cursor is: on a box slot, or on a party row. *)
type cursor = Box of int * int | Party of int

let to_slot cursor (column, row) =
  match cursor with
  | Box (c, r) -> horizontal (column - c) @ vertical (row - r)
  | Party p ->
      let landing = min p (Screen.rows - 1) in
      repeat (column + 1) Wire.Right @ vertical (row - landing)

(* Pick the Pokémon at the slot up, carry it Left onto the party row level
   with it, then to the first empty row, and drop it. *)
let withdraw_one cursor (column, row) ~target =
  to_slot cursor (column, row)
  @ Screen.pick_up
  @ repeat (column + 1) Wire.Left
  @ vertical (target - row)
  @ [ Screen.drop ]

let in_box_1 (column, row) =
  column >= 0 && column < Screen.columns && row >= 0 && row < Screen.rows

let check ~box_slots ~party_size =
  if box_slots = [] then Error "box_slots is empty"
  else if not (List.for_all in_box_1 box_slots) then
    Error "box_slots must be in Box 1's 6 columns and 5 rows"
  else if party_size < 1 || party_size + List.length box_slots > party_max then
    Error "the party has no room for box_slots"
  else Ok ()

let presses ~box_slots ~party_size =
  let* () = check ~box_slots ~party_size in
  let _, _, moves =
    List.fold_left
      (fun (cursor, target, acc) slot ->
        (Party target, target + 1, acc @ withdraw_one cursor slot ~target))
      (Box (0, 0), party_size, [])
      box_slots
  in
  Ok moves

type args = { box_slots : (int * int) list; party_size : int }

let slot_of_json where = function
  | `List [ `Int c; `Int r ] -> Ok (c, r)
  | _ ->
      Json_field.error "%sbox_slots holds a pair that is not [column, row]."
        where

let args_of_json obj =
  let where = "withdraw_party args: " in
  let* slots = Json_field.field ~where "box_slots" obj in
  let* box_slots =
    match slots with
    | `List items -> Json_field.map_list (slot_of_json where) items
    | _ -> Json_field.error "%sbox_slots is not a list." where
  in
  let* party_size = Json_field.int ~where "party_size" obj in
  Ok { box_slots; party_size }

let withdrew_line box_slots =
  Printf.sprintf "SwSh box: withdrew %d Pokémon from Box 1."
    (List.length box_slots)

let run steps ~box_slots ~party_size =
  match presses ~box_slots ~party_size with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok moves -> Screen.run steps moves ~done_line:(withdrew_line box_slots)

let action steps _ obj =
  match args_of_json obj with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok { box_slots; party_size } -> run steps ~box_slots ~party_size
