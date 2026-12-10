module B = Box_view

let unsaved = "; Pokémon HOME left open, unsaved"
let read_ms = 2000
let settle_ms = 500
let confirm_ms = 300

(* The pane's slots [test] picks, once every slot reads ([known]). *)
let read_slots pane ~known test =
  let slots = B.all_slots pane in
  match
    Effects.await ~timeout_ms:read_ms (fun m -> List.for_all (known m) slots)
  with
  | Holds m -> Some (List.filter (test m) slots)
  | Timeout -> None

let steady ~what pane ~known test =
  Switch.Switch_presses.wait settle_ms;
  let first = read_slots pane ~known test in
  Switch.Switch_presses.wait confirm_ms;
  match (first, read_slots pane ~known test) with
  | Some a, Some b when a = b -> Ok a
  | _ -> Error (Printf.sprintf "%s did not read steadily%s" what unsaved)

let mark_read m s =
  Option.is_some (No_entry_mark.score m s)
  && Option.is_some (No_entry_mark.shield_score m s)

let slot_read m s = B.empty m s || B.occupied m s

let landed m ~from ~into =
  List.for_all (B.empty m) from && List.for_all (B.occupied m) into

let await_drop ~from ~into =
  match
    Effects.await ~timeout_ms:read_ms (fun m ->
        Home_menus.message_box m || landed m ~from ~into)
  with
  | Holds m ->
      if Home_menus.message_box m then Home_message.message m else Landed
  | Timeout -> Not_landed

let expect_moved ~from ~into msg =
  match Effects.await ~timeout_ms:read_ms (landed ~from ~into) with
  | Holds _ -> Ok ()
  | Timeout -> Error msg

let make ~log : Partial_box.game_steps =
  {
    read_marks =
      (fun () ->
        steady ~what:"HOME's no-entry marks" Home_box ~known:mark_read
          No_entry_mark.no_entry);
    read_occupied =
      (fun pane -> steady ~what:"a box" pane ~known:slot_read B.occupied);
    find_cursor = Box_pane.find_cursor;
    walk = Box_pane.walk;
    expect_cursor = Box_pane.expect_cursor;
    select_area = (fun a -> Box_pane.select (Partial_box.selection a));
    carry =
      (function
      | Home_box -> Box_pane.to_game_pane ()
      | Game_box -> Box_pane.to_home_pane ());
    drop = Box_pane.drop_box;
    await_drop;
    dismiss_message = Home_message.dismiss;
    cancel_hold = Box_pane.cancel_hold;
    expect_moved;
    log;
  }
