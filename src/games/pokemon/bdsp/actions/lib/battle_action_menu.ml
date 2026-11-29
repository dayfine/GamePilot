module Hud = Bdsp_readers.Battle_hud

(* TODO(test): only the action menu's row is read back. Battle_catch_steps
   still counts presses in the sub-menus it opens:
   - use_move: the move row, from Cursor.last_move (needs a move-cursor
     reader and captures of each row highlighted);
   - select_party_row: the party row, from the cursor model;
   - Heal_active: the Bag pocket and heal_row, so a wrong heal_row uses
     whatever item sits there (Battle_medicine's prompt check only proves
     some item reached it);
   - throw_ball: the ball carousel steps, with the ball's name not read. *)

let await_row timeout_ms accept =
  let selected m =
    Option.fold ~none:false ~some:accept (Hud.action_menu_row m)
  in
  match Effects.await ~timeout_ms selected with
  | Effects.Holds m -> (
      match Hud.action_menu_row m with
      | Some row -> Ok row
      | None -> Error "could not read the BDSP battle menu cursor")
  | Effects.Timeout -> Error "timed out waiting for the BDSP battle menu cursor"

let move ~navigate ~from_row ~to_row =
  let diff = to_row - from_row in
  if diff > 0 then navigate Wire.Down diff
  else if diff < 0 then navigate Wire.Up (-diff)

let verify_row ~timeout_ms ~navigate ~current row =
  if current = row then Ok ()
  else (
    move ~navigate ~from_row:current ~to_row:row;
    Result.map ignore (await_row timeout_ms (Int.equal row)))

let ( let* ) = Result.bind

let open_row ~timeout_ms ~navigate ~confirm ~settle_ms row =
  let* current = await_row timeout_ms (fun _ -> true) in
  let* () = verify_row ~timeout_ms ~navigate ~current row in
  confirm ();
  Switch.Switch_presses.wait settle_ms;
  Ok ()
