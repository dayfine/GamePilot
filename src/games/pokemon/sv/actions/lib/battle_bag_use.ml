open Sv_readers
module B = Pokemon_battle.Battle
open Battle_press

let bag_open_timeout_ms = 1_200
let bag_settle_ms = 1_200
let bag_apply_wait_ms = 3_000
let open_timeout_ms = 2_500
let battle_menu_slots = 4
let bag_slot = 2
let bag_back_attempts = 4
let bag_row_steps = 2 * Battle_bag.rows
let battle_menu () = Option.bind (read_frame ()) Battle_menu.read

let rec press_times n button =
  if n > 0 then (
    press button;
    press_times (n - 1) button)

let battle_menu_closed () =
  if Option.is_none (battle_menu ()) then Some () else None

(* B until the action menu is back: a message, the party column, the list
   and the Bag each take one. *)
let rec back_out_bag attempts =
  if attempts > 0 && Option.is_none (battle_menu ()) then (
    press ~cooldown_ms:settle_ms Wire.B;
    back_out_bag (attempts - 1))

let bag () = Option.map Battle_bag.read (read_frame ())
let bag_row () = Option.bind (read_frame ()) Battle_bag.row

let use_box_on row () =
  match Option.bind (read_frame ()) Battle_bag.use_box with
  | Some r when r = row -> Some ()
  | Some _ | None -> None

let use_box_gone () =
  match bag () with
  | Some (Battle_bag.Use_box _) | None -> None
  | Some _ -> Some ()

let bag_closed () =
  match bag () with Some Battle_bag.Closed -> Some () | Some _ | None -> None

(* Gives up: back to the action menu, the reason logged. *)
let give_up ~log why =
  back_out_bag bag_back_attempts;
  log ("SV battle: bag item unavailable: " ^ why);
  false

(* Use, then the member: the party column's cursor starts on the lead. The
   item is used once the Bag closes for the turn; a Bag still open (the item
   would have no effect) is backed out of. *)
let apply_heal_item ~log ~row target_slot =
  press ~cooldown_ms:settle_ms Wire.A;
  ignore (wait_until ~timeout_ms:open_timeout_ms use_box_gone);
  press_times target_slot Wire.Down;
  press ~cooldown_ms:settle_ms Wire.A;
  match wait_until ~timeout_ms:bag_apply_wait_ms bag_closed with
  | Some () ->
      log (Printf.sprintf "SV battle: used healing item (Medicine row %d)" row);
      true
  | None -> give_up ~log (Printf.sprintf "row %d's item was not used" row)

(* GamePilot's own (the fork's SV battles never use an item): Bag on the
   action menu, the item's row stepped to by the list's highlight, A, and the
   Use box read beside that row before Use is pressed. *)
let use_item ~log (item : unit B.item) =
  ignore (step_cursor ~read:battle_menu ~max_steps:battle_menu_slots bag_slot);
  press ~cooldown_ms:settle_ms Wire.A;
  ignore (wait_until ~timeout_ms:bag_open_timeout_ms battle_menu_closed);
  wait_ms bag_settle_ms;
  if not (step_cursor ~read:bag_row ~max_steps:bag_row_steps item.row) then
    give_up ~log (Printf.sprintf "row %d not reached in the Bag" item.row)
  else (
    press ~cooldown_ms:settle_ms Wire.A;
    match wait_until ~timeout_ms:open_timeout_ms (use_box_on item.row) with
    | Some () ->
        apply_heal_item ~log ~row:item.row
          (Option.value ~default:0 item.on_slot)
    | None -> give_up ~log (Printf.sprintf "no Use box beside row %d" item.row))
