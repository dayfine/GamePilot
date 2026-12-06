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
    press ~cooldown_ms:settle_ms Wire.B;
    false)

let send_in_slot ~log slot =
  step_cursor ~read:party_menu ~max_steps:party_slots slot
  && confirm_send_in ~log slot

let send_in ~log ~slot =
  let backups = List.init (party_slots - 1) (fun index -> index + 1) in
  send_in_slot ~log slot
  || List.exists
       (fun backup -> backup <> slot && send_in_slot ~log backup)
       backups
