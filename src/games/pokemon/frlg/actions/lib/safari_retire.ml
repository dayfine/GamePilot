module M = Menu_input
module Names = Start_menu_names

let choose_retire ~log =
  Menu_cursor.open_start_menu ();
  match Names.row_of "RETIRE" (Names.read_rows ()) with
  | Some row ->
      log (Printf.sprintf "Safari: RETIRE on row %d." row);
      Menu_cursor.choose ~code:"no_start_menu" Menu_cursor.start_menu row
        ~taken:Menu_cursor.start_menu_taken
  | None ->
      M.close "the Start menu" Frlg_readers.Start_menu.start_menu_open;
      M.fail "retire_not_on_menu" "no RETIRE row: not in the Safari Zone"

let retire ~log () =
  log "Safari: retiring to the gate.";
  choose_retire ~log;
  if not (M.answer_yes_if_asked ~timeout_ms:M.screen_timeout_ms) then
    M.fail "retire_no_question" "no YES/NO after RETIRE";
  Overworld_return.mash_until_overworld ~log ()

let handlers ~log =
  let run (_ : Pokemon_engine.Plan.event) (_ : Json_field.obj) =
    M.run (retire ~log)
  in
  [ ("safari_retire", run) ]
