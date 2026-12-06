module Failure = Engine_run.Failure
module Input = Switch.Menu_input

type move = { button : Wire.button; release_ms : int }

let ( let* ) = Result.bind
let nav_ms = 400
let menu_ms = 800
let pick_ms = 600
let drop_ms = 800
let party_screen_ms = 1_800
let box_open_ms = 2_500
let box_close_ms = 2_000
let back_timeout_ms = 1_500
let back_tries = 3

(* The X menu's close fades out after it stops reading as open; a walk started
   at once sees the fade as a stall (2026-12-06). *)
let overworld_settle_ms = 1_500
let box_rows = 5
let box_columns = 6
let step button release_ms = { button; release_ms }
let repeat n button = List.init n (fun _ -> step button nav_ms)

let check_rows ~first_column rows =
  let rec ascending = function
    | a :: (b :: _ as rest) -> a < b && ascending rest
    | _ -> true
  in
  if rows = [] then Error "party_rows is empty"
  else if List.exists (fun r -> r < 0 || r >= box_rows) rows then
    Error "party_rows must be 0 to 4"
  else if not (ascending rows) then
    Error "party_rows must be ascending and distinct"
  else if first_column < 0 || first_column + List.length rows > box_columns then
    Error "first_column leaves too few of Box 1's 6 columns for party_rows"
  else Ok ()

(* From box slot (column, row) to the party row [target], pick it up, carry it
   to box column [k] on its own row and drop it. The cursor only ever goes
   down: after a drop it rests on that row, and the next target is never above
   it, since the rows ascend and the party closes each gap by one. *)
let deposit_one ~column ~row ~k target =
  repeat (column + 1) Wire.Left
  @ repeat (target - row) Wire.Down
  @ [ step Wire.A menu_ms; step Wire.A pick_ms ]
  @ repeat (k + 1) Wire.Right
  @ [ step Wire.A drop_ms ]

let presses ?(first_column = 0) ~party_rows () =
  let* () = check_rows ~first_column party_rows in
  let _, _, moves =
    List.fold_left
      (fun ((column, row, acc), k) original ->
        let target = original - k in
        let k_column = first_column + k in
        ( (k_column, target, acc @ deposit_one ~column ~row ~k:k_column target),
          k + 1 ))
      ((0, 0, []), 0)
      party_rows
    |> fst
  in
  Ok moves

type args = { party_rows : int list; first_column : int }

let row_of_json where = function
  | `Int r -> Ok r
  | _ -> Json_field.error "%sparty_rows holds a non-integer." where

let party_rows_of_json where = function
  | `List items -> Json_field.map_list (row_of_json where) items
  | _ -> Json_field.error "%sparty_rows is not a list." where

let first_column_of_args where args =
  match List.assoc_opt "first_column" args with
  | None -> Ok 0
  | Some (`Int c) -> Ok c
  | Some _ -> Json_field.error "%sfirst_column is not an integer." where

let args_of_json args =
  let where = "deposit_party args: " in
  let* rows = Json_field.field ~where "party_rows" args in
  let* party_rows = party_rows_of_json where rows in
  let* first_column = first_column_of_args where args in
  Ok { party_rows; first_column }

let input (steps : Menu_control.game_steps) :
    Menu_control.screen Input.game_steps =
  { read_screen = steps.read_screen; submit = steps.submit; now = steps.now }

(* B closes the box, whose animation swallows a second B pressed too soon;
   then B from the party screen until the X menu shows. *)
let back_to_menu inp =
  Input.press inp Wire.B box_close_ms;
  let at_menu () =
    Input.wait_for inp ~timeout_ms:back_timeout_ms
      (fun (s : Menu_control.screen) -> s.main_menu)
  in
  let rec go tries =
    if tries = 0 then
      Error
        (Failure.cause "box_not_closed"
           "B did not return from the box to the SwSh X menu")
    else (
      Input.press inp Wire.B nav_ms;
      if at_menu () then Ok () else go (tries - 1))
  in
  go back_tries

let in_box (steps : Menu_control.game_steps) moves ~done_line =
  let inp = input steps in
  let* () = Menu_control.open_menu steps in
  Input.press inp Wire.Right nav_ms;
  Input.press inp Wire.A party_screen_ms;
  Input.press inp Wire.R box_open_ms;
  List.iter (fun m -> Input.press inp m.button m.release_ms) moves;
  let* () = back_to_menu inp in
  Input.press inp Wire.Left nav_ms;
  steps.log done_line;
  let* () = Menu_control.close_menu steps in
  steps.submit [ Wire.Wait { wait_ms = overworld_settle_ms } ];
  Ok ()

let deposited_line party_rows =
  Printf.sprintf "SwSh box: deposited party rows %s into Box 1."
    (String.concat ", " (List.map string_of_int party_rows))

let run (steps : Menu_control.game_steps) ?first_column ~party_rows () =
  match presses ?first_column ~party_rows () with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok moves -> in_box steps moves ~done_line:(deposited_line party_rows)

let action steps _ args =
  match args_of_json args with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok { party_rows; first_column } -> run steps ~first_column ~party_rows ()
