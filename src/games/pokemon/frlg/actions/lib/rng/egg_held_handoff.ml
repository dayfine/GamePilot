(* GamePilot's own: 02's saved held frame, for 03 (Frlg_rng.Egg_held_commit);
   the fork keeps it in memory across one program's phases. *)

module C = Frlg_rng.Egg_held_commit
module H = Frlg_rng.Rng_calibration_history
module P = Egg_rng_plan

let commit_of (plan : P.plan) (saved : Egg_held_phase.saved_held) : C.t =
  {
    species = plan.species;
    seed = saved.frame.seed;
    advance = saved.frame.advance;
    verified = saved.verified;
    aim = plan.aim.choice;
  }

let write ~log (h : Egg_history_persistence.t) c =
  let path = C.path_beside h.path in
  match C.record ~path ~console_id:h.console_id c with
  | Ok () ->
      log ("Egg RNG: the commit's held frame kept for 03: " ^ C.describe c ^ ".")
  | Error e -> log ("Egg RNG: could not keep the commit's held frame: " ^ e)

let record ~log history plan (end_, _) =
  (match (end_, history) with
  | Egg_held_phase.Committed saved, Some h ->
      write ~log h (commit_of plan saved)
  | _ -> ());
  end_

let correct_commit ~log (h : Egg_history_persistence.t) ~(missed : H.state)
    ~(found : H.state) =
  match C.load ~path:(C.path_beside h.path) ~console_id:h.console_id with
  | Error e -> log ("Egg RNG: the held commit file did not read: " ^ e)
  | Ok (Some c) when c.seed = missed.seed && c.advance = missed.advance ->
      write ~log h
        { c with seed = found.seed; advance = found.advance; verified = false }
  | Ok _ -> ()

(* 02's hits on the missed frame would make its next run commit on them
   again: the frame found takes their place. *)
let correct_hits ~log ~missed ~found place =
  let place = Some place in
  let initial = Frlg_rng.Rng_timings.no_calibrations in
  match Egg_history_persistence.load ~log:ignore place Held ~initial with
  | Some h when List.exists (fun (_, s) -> s = missed) h.held.entries ->
      Egg_resumed_hit.restart ~log h [ found ]
      |> Egg_history_persistence.save ~log place Held
  | _ -> ()

let correct ~log history ~missed ~found =
  Option.iter
    (fun h ->
      correct_commit ~log h ~missed ~found;
      List.iter
        (correct_hits ~log ~missed ~found)
        (Egg_history_persistence.same_held h))
    history

let held_pinned options =
  Option.is_some (Run_options.find options "held_seed")
  || Option.is_some (Run_options.find options "held_advance")

let aim_at_frame (p : P.plan) (frame : H.state) ~verified =
  {
    p with
    held_seed = Some frame.seed;
    held_advances = (frame.advance, frame.advance);
    held_unverified = not verified;
  }

let with_held_commit ~options (p : P.plan) (c : C.t) =
  if p.phase <> P.Pickup || held_pinned options || c.species <> p.species then
    None
  else
    let frame : H.state = { seed = c.seed; advance = c.advance } in
    let p = aim_at_frame p frame ~verified:c.verified in
    Some { p with aim = { p.aim with choice = c.aim } }

let log_aim ~log (plan : P.plan) (c : C.t) =
  let name = Frlg_rng.Egg_target.aim_name in
  log ("Egg RNG: aiming at 02's saved held frame: " ^ C.describe c ^ ".");
  if c.aim <> plan.aim.choice then
    log
      (Printf.sprintf
         "Egg RNG: 02 saved it for aim=%s, so that is used, not aim=%s."
         (name c.aim) (name plan.aim.choice))

let aim_at ~log ~options plan c =
  match with_held_commit ~options plan c with
  | None -> plan
  | Some pinned ->
      log_aim ~log plan c;
      pinned

let aim ~log ~options persistence plan =
  match persistence with
  | None -> plan
  | Some (p : Rng_miss_calibration.persistence) -> (
      let path = C.path_beside p.path in
      match C.load ~path ~console_id:p.console_id with
      | Error e ->
          log ("Egg RNG: the held commit file did not read: " ^ e);
          plan
      | Ok None -> plan
      | Ok (Some c) -> aim_at ~log ~options plan c)
