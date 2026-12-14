type t = { field_moves : string option list }

let plain_rows = 4

let row_of t move =
  Option.map (( + ) 1) (List.find_index (( = ) (Some move)) t.field_moves)

let all_read t = List.for_all Option.is_some t.field_moves

(* CANCEL, ITEM and SWITCH under the field moves, SUMMARY over them: four rows
   plus one per field move. A lone member's menu has no SWITCH
   (pokefirered SetPartyMonFieldSelectionActions adds it only when party slot
   2 holds a Pokémon), so one row fewer under the moves. *)
let below_moves ~switch = if switch then 3 else 2

let of_rows ~switch ~rows ~name =
  let below_moves = below_moves ~switch in
  let moves = max 0 (rows - below_moves - 1) in
  (* From the top: the field move under SUMMARY first. *)
  {
    field_moves = List.init moves (fun c -> name (below_moves + moves - 1 - c));
  }

(* The row's name among the field moves' names, as its slug. *)
let read_name k =
  let names =
    List.filter_map
      (fun slug ->
        Option.map
          (fun name -> (slug, name))
          (Frlg_text.Move_names.name (Text_data.move_names ()) slug))
      Frlg_text.Member_menu_lines.field_moves
  in
  match
    Frlg_text.Line_reading.read (Text_data.glyphs ())
      (Frlg_text.Member_menu_lines.row k)
      (List.map snd names)
  with
  | Ok (Read { text; _ }) ->
      Option.map fst (List.find_opt (fun (_, n) -> n = text) names)
  | Ok (No_match _) | Error _ -> None

(* SWITCH's row, counted up from CANCEL's 0, when the menu has one. *)
let switch_row = 2

let shows_switch () =
  match
    Frlg_text.Line_reading.read (Text_data.glyphs ())
      (Frlg_text.Member_menu_lines.row switch_row)
      [ "SWITCH" ]
  with
  | Ok (Read _) -> true
  | Ok (No_match _) | Error _ -> false

let read () =
  Option.map
    (fun rows -> of_rows ~switch:(shows_switch ()) ~rows ~name:read_name)
    (Option.bind (Effects.read ()) Frlg_readers.Member_menu.rows)
