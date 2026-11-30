module Cursor = Bdsp_actions.Battle_party_cursor

type t = { party_rows : int list; fainted : int list }

let party_size = 6
let ( let* ) = Result.bind

let parse_slots ~key text =
  let parts = String.split_on_char ',' text |> List.map String.trim in
  let slot s =
    match int_of_string_opt s with
    | Some n when n >= 1 && n <= party_size -> Ok n
    | Some _ | None ->
        Error (Printf.sprintf "%s: %S is not a party slot (1-6)" key s)
  in
  List.fold_right
    (fun s acc ->
      let* acc = acc in
      let* n = slot s in
      Ok (n :: acc))
    parts (Ok [])

let parse_rows opts ~lead_slot =
  match Run_options.find opts "battle_rows" with
  | None -> Ok (Cursor.lead_rows ~party_size ~lead:lead_slot)
  | Some text ->
      let* rows = parse_slots ~key:"battle_rows" text in
      Result.map_error (fun e -> "battle_rows: " ^ e) (Cursor.check_rows rows)

let parse_fainted opts ~party_rows =
  match Run_options.find opts "fainted_slots" with
  | None -> Ok []
  | Some text ->
      let* slots = parse_slots ~key:"fainted_slots" text in
      let on_field = List.filteri (fun i _ -> i = 0) party_rows in
      if List.exists (fun s -> List.mem s slots) on_field then
        Error "fainted_slots: names the Pokémon on the field"
      else Ok slots

let of_run_options opts ~lead_slot =
  let* party_rows = parse_rows opts ~lead_slot in
  let* fainted = parse_fainted opts ~party_rows in
  Ok { party_rows; fainted }

let slots_text slots = String.concat "," (List.map string_of_int slots)

let format_summary t =
  Printf.sprintf "battle_rows=%s fainted=%s" (slots_text t.party_rows)
    (if t.fainted = [] then "none" else slots_text t.fainted)
