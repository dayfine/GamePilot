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
let use_box_presses = 3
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

let party_cursor () = Option.bind (read_frame ()) Battle_bag.party_cursor

(* The party column's cursor stepped to [target_slot] by its arrow
   ({!Battle_bag.party_cursor}): read once it shows, and on that row before A
   is pressed. *)
let cursor_on_target target_slot =
  Option.is_some (wait_until ~timeout_ms:open_timeout_ms party_cursor)
  && step_cursor ~read:party_cursor ~max_steps:Battle_bag.party_rows target_slot

(* Use, then the member. Unchecked, the party column's cursor is taken to
   start on the lead and Down is pressed [target_slot] times; with
   [check_target], the cursor is read onto the member, and a column not read
   there gives up rather than heal someone else. The item is used once the
   Bag closes for the turn; a Bag still open (the item would have no effect)
   is backed out of. *)
let apply_heal_item ~log ~check_target ~row target_slot =
  press ~cooldown_ms:settle_ms Wire.A;
  ignore (wait_until ~timeout_ms:open_timeout_ms use_box_gone);
  let on_target =
    if check_target then cursor_on_target target_slot
    else (
      press_times target_slot Wire.Down;
      true)
  in
  if not on_target then
    give_up ~log
      (Printf.sprintf "the party column's cursor was not read on row %d"
         target_slot)
  else (
    press ~cooldown_ms:settle_ms Wire.A;
    match wait_until ~timeout_ms:bag_apply_wait_ms bag_closed with
    | Some () ->
        log
          (Printf.sprintf "SV battle: used healing item (Medicine row %d)" row);
        true
    | None -> give_up ~log (Printf.sprintf "row %d's item was not used" row))

(* A on [row] until its Use box shows, at most [use_box_presses] times: the
   game can drop an A on the list. A is pressed again only while the list
   still lights [row], so a box opened late is never pressed through. *)
let no_box_line row press_no =
  Printf.sprintf
    "SV battle: no Use box beside row %d after A %d of %d; the list still \
     lights it, A again"
    row press_no use_box_presses

let rec open_use_box ~log row press_no =
  press ~cooldown_ms:settle_ms Wire.A;
  match wait_until ~timeout_ms:open_timeout_ms (use_box_on row) with
  | Some () -> true
  | None when press_no < use_box_presses && bag_row () = Some row ->
      log (no_box_line row press_no);
      open_use_box ~log row (press_no + 1)
  | None -> false

(* The item on [row]: stepped to by the list's highlight, A, and the Use box
   read beside that row before Use is pressed. *)
let use_row ~log ~check_target ~on_slot row =
  if not (step_cursor ~read:bag_row ~max_steps:bag_row_steps row) then
    give_up ~log (Printf.sprintf "row %d not reached in the Bag" row)
  else if open_use_box ~log row 1 then
    apply_heal_item ~log ~check_target ~row (Option.value ~default:0 on_slot)
  else give_up ~log (Printf.sprintf "no Use box beside row %d" row)

(* Bag on the action menu, then a wait while it opens. *)
let open_bag () =
  ignore (step_cursor ~read:battle_menu ~max_steps:battle_menu_slots bag_slot);
  press ~cooldown_ms:settle_ms Wire.A;
  ignore (wait_until ~timeout_ms:bag_open_timeout_ms battle_menu_closed);
  wait_ms bag_settle_ms

(* GamePilot's own (the fork's SV battles never use an item). *)
let use_item ?(check_target = false) ~log (item : unit B.item) =
  open_bag ();
  use_row ~log ~check_target ~on_slot:item.on_slot item.row

(* Each row's item over a few frames: the lit row's icon sways, so a row
   unread on one frame may read on the next. Rows in order. *)
let read_attempts = 4

(* Row [r]'s item: as read before, else on this frame. *)
let row_item icons m found r =
  match List.assoc_opt r found with
  | Some item -> Some (r, item)
  | None ->
      Option.map (fun item -> (r, item)) (Battle_bag_icons.read_row icons m r)

let bag_list_shown m =
  match Battle_bag.read m with
  | Battle_bag.List _ -> true
  | Closed | Use_box _ -> false

let read_once icons found =
  match read_frame () with
  | Some m when bag_list_shown m ->
      List.filter_map (row_item icons m found)
        (List.init Battle_bag.rows Fun.id)
  | Some _ | None -> found

let read_rows icons =
  let rec go n found =
    if n = 0 then found else go (n - 1) (read_once icons found)
  in
  go read_attempts []

let rows_to_string rows =
  String.concat ", "
    (List.map
       (fun (r, item) ->
         Printf.sprintf "row %d %s" r (Battle_bag_icons.item_name item))
       rows)

let use_kind ?(check_target = false) ~log ~picture ~icons ~on_slot kind =
  open_bag ();
  let rows =
    Effects.with_probes (Battle_bag_icons.probes ~picture) (fun () ->
        read_rows icons)
  in
  log ("SV battle: the Bag reads " ^ rows_to_string rows);
  match Heal_item_choice.row_for kind rows with
  | None ->
      give_up ~log
        (Printf.sprintf "no %s item read in the Bag"
           (Heal_policy.Heal_rule.item_kind_name kind))
  | Some (row, item) ->
      log
        (Printf.sprintf "SV battle: %s for %s on row %d"
           (Battle_bag_icons.item_name item)
           (Heal_policy.Heal_rule.item_kind_name kind)
           row);
      use_row ~log ~check_target ~on_slot row
