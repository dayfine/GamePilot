module Failure = Engine_run.Failure
module Screen = Box_screen

let ( let* ) = Result.bind

let check_rows ~first_column rows =
  let rec ascending = function
    | a :: (b :: _ as rest) -> a < b && ascending rest
    | _ -> true
  in
  if rows = [] then Error "party_rows is empty"
  else if List.exists (fun r -> r < 0 || r >= Screen.rows) rows then
    Error "party_rows must be 0 to 4"
  else if not (ascending rows) then
    Error "party_rows must be ascending and distinct"
  else if first_column < 0 || first_column + List.length rows > Screen.columns
  then Error "first_column leaves too few of Box 1's 6 columns for party_rows"
  else Ok ()

(* From box slot (column, row) to the party row [target], pick it up, carry it
   to box column [k] on its own row and drop it. Left from box column 0 lands
   on the party row level with the cursor; A on a party Pokémon opens its menu,
   Move first. The cursor only ever goes down: the next target is never above
   it, since the rows ascend and the party closes each gap by one. *)
let deposit_one ~column ~row ~k target =
  Screen.navigate (column + 1) Wire.Left
  @ Screen.navigate (target - row) Wire.Down
  @ Screen.pick_up
  @ Screen.navigate (k + 1) Wire.Right
  @ [ Screen.drop ]

let presses ?(first_column = 0) ~party_rows () =
  let* () = check_rows ~first_column party_rows in
  let _, _, moves =
    List.fold_left
      (fun ((column, row, acc), k) original ->
        let target = original - k in
        let k_column = first_column + k in
        ( (k_column, target, acc @ deposit_one ~column ~row ~k:k_column target),
          k + 1 ))
      (* The box opens with the cursor on Box 1's top-left slot. *)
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

let deposited_line party_rows =
  Printf.sprintf "SwSh box: deposited party rows %s into Box 1."
    (String.concat ", " (List.map string_of_int party_rows))

let run (steps : Menu_control.game_steps) ?first_column ~party_rows () =
  match presses ?first_column ~party_rows () with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok moves -> Screen.run steps moves ~done_line:(deposited_line party_rows)

let action steps _ args =
  match args_of_json args with
  | Error msg -> Error (Failure.cause ~repeats:true "bad_args" msg)
  | Ok { party_rows; first_column } -> run steps ~first_column ~party_rows ()
