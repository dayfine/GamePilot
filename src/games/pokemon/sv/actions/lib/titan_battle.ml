module SB = Pokemon_battle.Scripted_battle
open Battle_press

type game_steps = {
  confirm_titan : unit -> (unit, string) result;
  play_phase : end_on_dialog:bool -> double:bool -> (unit, string) result;
  resume_after_talk : unit -> (unit, string) result;
  log : string -> unit;
}

let ( let* ) = Result.bind

let rec play_phases steps ~phase ~phases ~ends ~double_phases =
  let last = phase = phases in
  let double = List.mem phase double_phases in
  steps.log
    (Printf.sprintf "SV titan battle: phase %d of %d%s." phase phases
       (if double then " (a double battle)" else ""));
  let end_on_dialog = (not last) || ends = Sv_rules.Action.Closing_dialog in
  let* () = steps.play_phase ~end_on_dialog ~double in
  if last then Ok ()
  else
    let* () = steps.resume_after_talk () in
    play_phases steps ~phase:(phase + 1) ~phases ~ends ~double_phases

let run ?(double_phases = []) steps ~phases ~ends =
  if phases < 1 then Error "SV titan battle: phases must be at least 1."
  else
    let* () = steps.confirm_titan () in
    play_phases steps ~phase:1 ~phases ~ends ~double_phases

(* The fork's dialog clearing, stopping at the battle menu: its wait for the
   next dialog box or the battle menu, A every 25 s while it waits, and 5 min
   in all. *)
let clear_talk_wait_ms = 30_000
let blind_a_every_ms = 25_000
let clear_talk_limit_ms = 300_000

(* The fork's A on a dialog box: 160 ms held, 840 ms after. *)
let press_a () = Story_input.press submit Wire.A

let talk_failed what =
  Error ("SV titan battle: " ^ what ^ " after the talk inside the battle.")

let rec clear_talk ~start ~last_seen ~last_a =
  let now = now_ms () in
  match read_frame () with
  | Some m when Option.is_some (Sv_readers.Battle_menu.read m) -> Ok ()
  | Some m when Sv_readers.Dialog_box.read m = Sv_readers.Dialog_box.Finished ->
      press_a ();
      clear_talk ~start ~last_seen:now ~last_a:now
  | Some _ | None ->
      if now - start >= clear_talk_limit_ms then
        talk_failed "no battle menu within 5 min"
      else if now - last_seen >= clear_talk_wait_ms then
        talk_failed "no dialog box or battle menu for 30 s"
      else if now - last_a >= blind_a_every_ms then (
        press_a ();
        clear_talk ~start ~last_seen ~last_a:now)
      else (
        wait_ms poll_ms;
        clear_talk ~start ~last_seen ~last_a)

let resume_after_talk ~picture ~log () =
  log "SV titan battle: the talk inside the battle: A until the battle menu.";
  let probes =
    Sv_readers.Dialog_box.probes ~picture
    @ Sv_readers.Battle_menu.probes ~picture
  in
  Effects.with_probes probes (fun () ->
      let start = now_ms () in
      clear_talk ~start ~last_seen:start ~last_a:start)

(* "Use next Pokemon?" Yes: a Titan cannot be fled. *)
let script ~moves = { (Trainer_battle.script ~moves) with use_next = true }

let finish ~log = function
  | SB.Over _ as over ->
      log ("SV titan battle: " ^ SB.describe over);
      Ok ()
  | SB.Failed _ as failed -> Error ("SV titan battle: " ^ SB.describe failed)

let play_phase ~picture ~log ~moves ~end_on_dialog ~double =
  let probes =
    Battle_steps.probes ~end_on_dialog ~wild:true ~double ~picture ()
  in
  Effects.with_probes probes (fun () ->
      let steps =
        Battle_steps.make ~end_on_dialog ~wild:true ~double ~picture ~log ()
      in
      finish ~log (SB.run ~log steps (script ~moves)))

let confirm_titan ~log () =
  log
    "SV titan battle: the Titan's HP bar is not checked (no reader yet; the \
     fork's check of the Titan's HP bar).";
  Ok ()

let live_game_steps ~moves ~picture ~log =
  {
    confirm_titan = confirm_titan ~log;
    play_phase = play_phase ~picture ~log ~moves;
    resume_after_talk = resume_after_talk ~picture ~log;
    log;
  }
