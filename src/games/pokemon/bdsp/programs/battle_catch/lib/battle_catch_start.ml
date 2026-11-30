module Cursor = Bdsp_actions.Battle_party_cursor
module Rows = Bdsp_actions.Medicine_pocket_rows

type t = {
  party_rows : int list;
  fainted : int list;
  medicines : Rows.t;
  medicine_order : string list;
}

let party_size = 6
let max_count = 99
let max_row = 20
let full_restore = "Full Restore"
let max_potion = "Max Potion"

(* Console A's Medicine pocket (2026-11-29): Potion, Fresh Water, Super
   Potion, Hyper Potion, Max Potion, Full Restore. *)
let default_max_potion_row = 4
let default_full_restore_row = 5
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

let int_opt opts key ~default ~max =
  Battle_catch_ranges.int_opt ~key ~default ~min:0 ~max opts

let parse_medicine opts ~name ~count_key ~row_key ~default_row =
  let* count = int_opt opts count_key ~default:0 ~max:max_count in
  let* row = int_opt opts row_key ~default:default_row ~max:max_row in
  Ok { Rows.name; row; count }

(* Full Restore first, then Max Potion, as the high-risk heals of the fork's
   PokemonFRLG_AutoStoryBattlePolicy.cpp. *)
let parse_medicines opts =
  let* restores =
    parse_medicine opts ~name:full_restore ~count_key:"full_restores"
      ~row_key:"full_restore_row" ~default_row:default_full_restore_row
  in
  let* potions =
    parse_medicine opts ~name:max_potion ~count_key:"max_potions"
      ~row_key:"max_potion_row" ~default_row:default_max_potion_row
  in
  Rows.make [ restores; potions ]

let of_run_options opts ~lead_slot =
  let* party_rows = parse_rows opts ~lead_slot in
  let* fainted = parse_fainted opts ~party_rows in
  let* medicines = parse_medicines opts in
  Ok
    {
      party_rows;
      fainted;
      medicines;
      medicine_order = [ full_restore; max_potion ];
    }

let slots_text slots = String.concat "," (List.map string_of_int slots)

let format_summary t =
  let held =
    List.map
      (fun (name, n) -> Printf.sprintf "%s x%d" name n)
      (Rows.held t.medicines)
  in
  Printf.sprintf "battle_rows=%s fainted=%s medicines=%s"
    (slots_text t.party_rows)
    (if t.fainted = [] then "none" else slots_text t.fainted)
    (if held = [] then "none" else String.concat "," held)
