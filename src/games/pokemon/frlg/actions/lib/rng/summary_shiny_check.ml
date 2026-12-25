module M = Menu_input

let star_timeout_ms = 1000

(* Kept for good in the run folder (Effects.keep_run_frame). *)
let keep_shiny_frame ~log ~species moment =
  Option.iter
    (fun path -> log ("Kept the shiny's frame: " ^ path))
    (Effects.keep_run_frame (Printf.sprintf "shiny-%s-%s" species moment))

let caught_species ~log ~species = function
  | None ->
      log
        ("Wild RNG: the catch's species did not read; taken as the target "
       ^ species ^ ".");
      species
  | Some read when read <> species ->
      log
        (Printf.sprintf "Wild RNG: caught a shiny %s, not the target %s." read
           species);
      read
  | Some read -> read

(* The species on the open info page, when [check_species]: the RNG may land
   on another slot of the table, whose shiny is kept but is not the target. *)
let shown_species ~log ~check_species ~species =
  if check_species then
    caught_species ~log ~species
      (Summary_paging.settled Party_species.read_shown)
  else species

let check_open_summary ~log ~check_species ~on_star ~species ~slot ~read_miss ()
    =
  Summary_moves.open_summary slot;
  let shiny =
    match
      Effects.await ~timeout_ms:star_timeout_ms Frlg_readers.Shiny_star.shiny
    with
    | Holds _ -> true
    | Timeout -> false
  in
  log
    (Printf.sprintf "Wild RNG: slot %d's summary %s the shiny star." slot
       (if shiny then "shows" else "does not show"));
  let result =
    if shiny then (
      let caught = shown_species ~log ~check_species ~species in
      keep_shiny_frame ~log ~species:caught "summary";
      on_star caught;
      `Shiny caught)
    else if read_miss then
      `Not_shiny (Rng_miss_calibration.read_summary_miss ())
    else `Not_shiny None
  in
  M.close_to_overworld ~label:"summary" ~log;
  result

let check ~check_species ~on_star ~log ~species ~slot ~read_miss =
  Effects.with_probes
    (Frlg_readers.Summary_screen.probes @ Frlg_readers.Shiny_star.probes)
    (check_open_summary ~log ~check_species ~on_star ~species ~slot ~read_miss)

let check_summary ~log ~species ~slot ~read_miss =
  match
    check ~check_species:false ~on_star:ignore ~log ~species ~slot ~read_miss
  with
  | `Shiny _ -> `Shiny
  | `Not_shiny _ as miss -> miss

let check_caught = check ~check_species:true
