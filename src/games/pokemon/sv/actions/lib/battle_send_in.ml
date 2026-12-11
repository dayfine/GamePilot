open Sv_readers
open Battle_press

let party_slots = 6
let party_menu () = Option.bind (read_frame ()) Battle_party_menu.read

let confirm_send_in ~log slot =
  log (Printf.sprintf "SV battle: sending in party slot %d" slot);
  press ~cooldown_ms:settle_ms Wire.A;
  press ~cooldown_ms:settle_ms Wire.A;
  wait_ms settle_ms;
  if Option.is_none (party_menu ()) then true
  else (
    (* A fainted member's refusal: one B finishes its line, one closes it. *)
    List.iter (press ~cooldown_ms:settle_ms) [ Wire.B; Wire.B ];
    false)

let reach_slot slot = step_cursor ~read:party_menu ~max_steps:party_slots slot

(* An A pressed as the list came up (the battle mashes A while a turn plays)
   opens a row's menu (Swap in), and Up/Down then move in it, not the list: a
   cursor that never reaches [slot] is closed with B, then stepped again
   (Ryme, testing-19). *)
let send_in_slot ~log slot =
  (reach_slot slot
  ||
  (log "SV battle: the send-in list's cursor did not move; B, then again";
   press ~cooldown_ms:settle_ms Wire.B;
   reach_slot slot))
  && confirm_send_in ~log slot

(* Each slot in turn; the game refuses a fainted one. *)
let send_in_any ~log slot =
  let backups = List.init (party_slots - 1) (fun index -> index + 1) in
  send_in_slot ~log slot
  || List.exists
       (fun backup -> backup <> slot && send_in_slot ~log backup)
       backups

(* A double reads the bars (two on the field); a single tries slots in turn. *)
let send_in ~log ~double ~slot =
  let screen () =
    Option.bind (read_frame ()) (fun m ->
        Option.map (fun _ -> m) (Battle_party_menu.read m))
  in
  let pick m = Battle_party_health.pick m ~bench:2 ~preferred:slot in
  match
    if double then Option.bind (wait_until ~timeout_ms:settle_ms screen) pick
    else None
  with
  | Some able -> send_in_slot ~log able
  | None -> send_in_any ~log slot
