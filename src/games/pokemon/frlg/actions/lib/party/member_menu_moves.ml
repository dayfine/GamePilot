type t = { field_moves : string option list }

let plain_rows = 4

let row_of t move =
  Option.map (( + ) 1) (List.find_index (( = ) (Some move)) t.field_moves)

let all_read t = List.for_all Option.is_some t.field_moves

(* CANCEL, ITEM and SWITCH under the field moves, SUMMARY over them: four rows
   plus one per field move; an egg's three-row menu reads as no menu. *)
let below_moves = 3

let of_rows ~rows ~name =
  let moves = max 0 (rows - plain_rows) in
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

let read () =
  Option.map
    (fun rows -> of_rows ~rows ~name:read_name)
    (Option.bind (Effects.read ()) Frlg_readers.Member_menu.rows)
