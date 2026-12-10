module M = Menu_input

let star_timeout_ms = 1000

(* Kept for good in the run folder (Effects.keep_run_frame). *)
let keep_shiny_frame ~log ~species moment =
  Option.iter
    (fun path -> log ("Kept the shiny's frame: " ^ path))
    (Effects.keep_run_frame (Printf.sprintf "shiny-%s-%s" species moment))

let check_open_summary ~log ~species ~slot ~read_miss () =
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
  if shiny then keep_shiny_frame ~log ~species "summary";
  let result =
    if shiny then `Shiny
    else if read_miss then
      `Not_shiny (Rng_miss_calibration.read_summary_miss ())
    else `Not_shiny None
  in
  M.close_to_overworld ~label:"summary" ~log;
  result

let check_summary ~log ~species ~slot ~read_miss =
  Effects.with_probes
    (Frlg_readers.Summary_screen.probes @ Frlg_readers.Shiny_star.probes)
    (check_open_summary ~log ~species ~slot ~read_miss)
