module H = Screen_graph.Held_screen
module Hud = Bdsp_readers.Battle_hud
module Moves = Bdsp_readers.Battle_move_list
module CR = Pokemon_catch.Catch_runner

(* How long the move list must read the same before its PP is read: past
   its fade-in, when its cells are not yet light. *)
let hold_ms = 150.

(* How long the list may stay up after A before the move counts as refused:
   a move that starts fades the list out at once. *)
let move_start_ms = 2000

(* The move's PP once the list has held still, [None] when it never did. *)
let read_pp ~read_timeout_ms move_slot =
  H.wait_for ~timeout_ms:read_timeout_ms
    (H.held hold_ms (fun m -> Moves.out_of_pp m move_slot))

let back_out ~tap ~menu_timeout_ms =
  tap Wire.B;
  match
    Effects.await ~timeout_ms:menu_timeout_ms (fun m ->
        Hud.action_menu_row m <> None)
  with
  | Effects.Holds _ -> Ok CR.Move_refused
  | Effects.Timeout -> Error "BDSP: no action menu after backing out of Fight"

let press_a ~log ~tap ~menu_timeout_ms move_slot =
  tap Wire.A;
  match
    Effects.await ~timeout_ms:move_start_ms (fun m -> not (Moves.shown m))
  with
  | Effects.Holds _ -> Ok CR.Done
  | Effects.Timeout ->
      log (Printf.sprintf "BDSP: move %d did not start; backing out" move_slot);
      back_out ~tap ~menu_timeout_ms

let read_and_confirm ~log ~tap ~read_timeout_ms ~menu_timeout_ms move_slot =
  match read_pp ~read_timeout_ms move_slot with
  | Some true ->
      log (Printf.sprintf "BDSP: move %d has no PP left; backing out" move_slot);
      back_out ~tap ~menu_timeout_ms
  | Some false -> press_a ~log ~tap ~menu_timeout_ms move_slot
  | None ->
      log "BDSP: move list not read; confirming the move unread";
      press_a ~log ~tap ~menu_timeout_ms move_slot

let ( let* ) = Result.bind

let use ~log ~navigate ~tap ~picture ~settle_ms ~timeout_ms ~from_row move_slot
    =
  log (Printf.sprintf "BDSP: Fight -> move %d (from %d)" move_slot from_row);
  let* () =
    Battle_action_menu.open_row ~timeout_ms ~navigate
      ~confirm:(fun () -> tap Wire.A)
      ~settle_ms 0
  in
  Battle_action_menu.move ~navigate ~from_row ~to_row:move_slot;
  Effects.with_probes (Moves.probes ~picture) (fun () ->
      read_and_confirm ~log ~tap ~read_timeout_ms:(settle_ms * 2)
        ~menu_timeout_ms:timeout_ms move_slot)
