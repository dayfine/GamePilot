module TC = Frlg_readers.Trade_center
open Link_input

let ( let* ) = Result.bind
let grid_cols = 2

let slot_coords slot =
  let idx = slot - Trade_plan.min_slot in
  (idx / grid_cols, idx mod grid_cols)

let next_cursor_button ~current ~target_slot =
  match current with
  | TC.Cancel -> Some Wire.Up
  | TC.Slot cur when cur = target_slot -> None
  | TC.Slot cur ->
      let r, c = slot_coords cur in
      let tr, tc = slot_coords target_slot in
      if c < tc then Some Wire.Right
      else if c > tc then Some Wire.Left
      else if r < tr then Some Wire.Down
      else Some Wire.Up

let move_toward c ~steps_left slot current =
  match next_cursor_button ~current ~target_slot:slot with
  | None ->
      menu c Wire.A;
      Done ()
  | Some _ when !steps_left <= 0 -> Fail "cursor limit"
  | Some btn ->
      decr steps_left;
      menu c btn;
      Continue

let to_slot c ~steps_left slot m =
  match TC.classify m with
  | TC.Trade_table (Some current) -> move_toward c ~steps_left slot current
  | _ -> Continue

let pick_trade c m =
  match TC.classify m with
  | TC.Action_menu ->
      menu c Wire.Down;
      menu c Wire.A;
      Done ()
  | _ -> Continue

let select c slot =
  if slot < Trade_plan.min_slot || slot > Trade_plan.max_slot then
    Error (Printf.sprintf "select_party_slot: slot %d out of range" slot)
  else
    let steps_left = ref c.max_cursor_steps in
    let* () =
      poll c ~timeout_ms:c.screen_timeout_ms ~label:"select_party_slot"
        (to_slot c ~steps_left slot)
    in
    poll c ~timeout_ms:c.screen_timeout_ms ~label:"select_party_slot.trade"
      (pick_trade c)

(* "Is this trade okay?" and "Cancel trade?" open on YES. *)
let yes_on_confirm c m =
  match TC.classify m with
  | TC.Confirm ->
      text c Wire.A;
      Done ()
  | _ -> Continue

let confirm c () =
  poll c ~timeout_ms:c.screen_timeout_ms ~label:"confirm" (yes_on_confirm c)

type move_prompt =
  | Asking_delete
  | Waiting_delete_close
  | Expecting_stop
  | Waiting_stop_close

type wait = {
  allow_evolution : bool;
  mutable away : bool;  (** The trade screen has gone (the trade started). *)
  mutable evolved : bool;
  mutable move_prompt : move_prompt;
  mutable last_prompt_press : float;
}

let tap_prompt c w btn =
  ignore
    (Effects.submit [ Wire.press ~hold_ms:c.hold_ms ~cooldown_ms:0 [ btn ] ]);
  w.last_prompt_press <- Effects.now ()

let can_press_prompt c w =
  Effects.now () -. w.last_prompt_press >= float_of_int c.text_gap_ms

let answer_stop c w ~on_yes =
  if on_yes then (
    w.move_prompt <- Waiting_stop_close;
    tap_prompt c w Wire.A)
  else tap_prompt c w Wire.Up

(* A YES/NO in the scenes is a move to learn: "Delete a move?" NO (B), then
   once the box closes and reopens for "Stop learning?", YES (A). Repeated
   frames of the same prompt retry the same button instead of toggling. *)
let learn_move_answer c w ~on_yes =
  if not (can_press_prompt c w) then ()
  else
    match w.move_prompt with
    | Asking_delete | Waiting_delete_close ->
        w.move_prompt <- Waiting_delete_close;
        tap_prompt c w Wire.B
    | Expecting_stop | Waiting_stop_close -> answer_stop c w ~on_yes

let clear_prompt w =
  match w.move_prompt with
  | Waiting_delete_close -> w.move_prompt <- Expecting_stop
  | Waiting_stop_close -> w.move_prompt <- Asking_delete
  | Asking_delete | Expecting_stop -> ()

let wait_step c w m =
  let screen = TC.classify m in
  (match screen with
  | TC.Dialog_prompt { yes_no = Some _; _ } -> ()
  | _ -> clear_prompt w);
  match screen with
  | TC.Trade_table (Some _) when w.away -> Done w.evolved
  | TC.Trade_table _ | TC.Action_menu | TC.Confirm -> Continue
  | TC.Evolution ->
      w.away <- true;
      if w.allow_evolution then w.evolved <- true;
      text c (if w.allow_evolution then Wire.A else Wire.B);
      Continue
  | TC.Scene_text | TC.Dialog_prompt { advance_arrow = true; yes_no = None } ->
      w.away <- true;
      text c Wire.A;
      Continue
  | TC.Dialog_prompt { yes_no = Some on_yes; _ } ->
      w.away <- true;
      learn_move_answer c w ~on_yes;
      Continue
  | TC.Dialog_prompt _ | TC.Black_fade | TC.Other ->
      w.away <- true;
      Continue

let wait_trade c ~allow_evolution =
  let w =
    {
      allow_evolution;
      away = false;
      evolved = false;
      move_prompt = Asking_delete;
      last_prompt_press = neg_infinity;
    }
  in
  poll c ~timeout_ms:c.trade_timeout_ms ~label:"wait_trade" (wait_step c w)

(* CANCEL is under the partner's grid only (pret trade.c,
   sCursorMoveDestinations): RIGHT off the player's grid, then these. UP wraps
   to CANCEL from the top of either column, but the left one's only when the
   partner has one or two Pokemon; else the right column is climbed. *)
let partner_to_cancel = Wire.[ Up; Right; Up; Up; Up ]

let partner_press presses =
  let n = List.length partner_to_cancel in
  List.nth partner_to_cancel (presses mod n)

let to_cancel c ~steps_left ~on_partner m =
  match TC.classify m with
  | TC.Trade_table (Some TC.Cancel) ->
      menu c Wire.A;
      Done ()
  | TC.Trade_table _ when !steps_left <= 0 -> Fail "cursor limit"
  | TC.Trade_table (Some (TC.Slot _)) ->
      decr steps_left;
      on_partner := 0;
      menu c Wire.Right;
      Continue
  | TC.Trade_table None ->
      decr steps_left;
      menu c (partner_press !on_partner);
      incr on_partner;
      Continue
  | _ -> Continue

let off_table m = not (TC.trade_table_shows m)

let exit c () =
  let steps_left = ref c.max_cursor_steps in
  let* () =
    poll c ~timeout_ms:c.screen_timeout_ms ~label:"exit_trade_table"
      (to_cancel c ~steps_left ~on_partner:(ref 0))
  in
  let* () = confirm c () in
  poll c ~timeout_ms:c.leave_timeout_ms ~label:"exit_trade_table.chair"
    (fun m -> if off_table m then Done () else Continue)
