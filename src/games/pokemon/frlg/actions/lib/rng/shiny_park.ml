let calibrate_park_miss ~log ~party (pc : Wild_rng.policy_catch_steps) =
  match
    Menu_input.run (fun () ->
        ignore (pc.on_miss ~party : Wild_rng.miss_catch option))
  with
  | Ok () -> ()
  | Error cause ->
      log
        ("Static RNG: calibration skipped: "
        ^ Pokemon_engine.Failure.cause_to_string cause)

let rec park_attempt ~log ~party ~left (pc : Wild_rng.policy_catch_steps) detect
    =
  if left <= 0 then Error "Static RNG: no shiny battle in the attempt budget."
  else if not (pc.find_encounter ()) then
    Error "Static RNG: could not enter the encounter."
  else
    let module Shiny = Frlg_readers.Shiny_encounter_reader in
    let reading = detect () in
    log ("Static RNG: " ^ Shiny.format_reading reading);
    match reading.verdict with
    | Shiny.Shiny -> Ok "Static RNG: shiny encounter parked at turn 1."
    | Shiny.Not_shiny ->
        calibrate_park_miss ~log ~party pc;
        park_attempt ~log ~party ~left:(left - 1) pc detect
    | Shiny.Unknown -> park_attempt ~log ~party ~left:(left - 1) pc detect

let run (steps : Wild_rng.game_steps) ~attempts ~party =
  match steps.policy_catch with
  | Some ({ detect_shiny = Some detect; _ } as pc) ->
      park_attempt ~log:steps.log ~party ~left:attempts pc detect
  | _ -> Error "Static RNG: parking on a shiny needs visual_shiny_check."
