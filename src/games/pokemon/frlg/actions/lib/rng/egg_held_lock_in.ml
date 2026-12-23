(* After a commit in Egg_held_phase (EggRng::held_frame_check,
   PokemonFRLG_EggRng.cpp): the held frame the save holds. *)

module H = Frlg_rng.Rng_calibration_history
open Egg_held_phase_types

let missed_after_save =
  "EggRng(): Missed held frame after saving. Restart the program after \
   repeating the manual in-game setup."

let show_state (s : H.state) = Printf.sprintf "%04X@%d" s.seed s.advance

(* GamePilot's own: the held frame the commit's save holds, from this egg's
   hits alone. The fork confirms on the history's newest entry, which an
   earlier run's hit (the saved histories) or a past egg can fill when this
   egg's search finds nothing new: 12-20, a Pichu save on another held frame
   was reported as the target's. One hit: that frame, the target's or not;
   several with the target among them: the target, unverified; else none. *)
let saved_frame t hits =
  let target : H.state = { seed = t.seed; advance = t.advance } in
  match List.sort_uniq compare hits with
  | [ only ] -> Some { frame = only; verified = true }
  | many when List.mem target many -> Some { frame = target; verified = false }
  | _ -> None

let off_target t frame =
  Printf.sprintf
    "The save holds held %s, not the target %s: the pickup must aim at it."
    (show_state frame)
    (show_state { seed = t.seed; advance = t.advance })

let saved_line t (f : saved_held) =
  match (f.frame.seed = t.seed && f.frame.advance = t.advance, f.verified) with
  | true, true -> "Hit the target held frame!"
  | true, false ->
      "Possibly hit the target held frame: the egg fits it and others; the \
       save is taken as the target's."
  | false, _ -> off_target t f.frame

let missed_after_save_with hits =
  Printf.sprintf "%s (this egg fits held %s)" missed_after_save
    (match hits with
    | [] -> "none"
    | _ -> String.concat ", " (List.map show_state hits))

(* Differs: the fork always hatches. An IV read wants an egg, and a logged
   commit saved nothing for 03 to check. *)
let hatches_after t = t.commit <> Save || t.iv_read <> None

let unchecked ~log t =
  log
    "Saved on the target seed: the save is taken as the target's, not \
     verified; the pickup's eggs check it (held_check yes hatches a test egg \
     here).";
  { frame = { H.seed = t.seed; advance = t.advance }; verified = false }

(* After a commit: this egg's hits name the frame saved. *)
let decide ~log t state hits =
  match (saved_frame t hits, t.commit) with
  | Some f, _ ->
      log (saved_line t f);
      Ok (Locked_in f, state)
  | None, (Save | Save_and_check) -> Error (missed_after_save_with hits)
  | None, Log_only ->
      log "Missed after the logged commit: nothing saved, so reset.";
      Ok (Missed_after_log, { state with previously_hit_held_frame = false })
