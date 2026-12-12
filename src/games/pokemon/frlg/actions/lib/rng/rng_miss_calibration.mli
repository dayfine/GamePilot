(** Live RNG miss-distance reporting and Switch timing auto-calibration shared
    by {!Gift_rng} and {!Wild_rng}.

    A non-shiny Summary reading is searched for among nearby seeds and advances
    ({!Frlg_rng.Rng_miss_search}); the miss is logged and its correction may be
    persisted. A miss matching several states is resolved across attempts as the
    fork's [update_history] ([PokemonFRLG_RngCalibration.cpp],
    {!Frlg_rng.Rng_uncertain_history}). *)

type summary_miss = {
  species : string option;
      (** Species slug read from Summary Page 1 ({!Party_species.read_shown}),
          or [None] if unread. *)
  observation : Frlg_rng.Rng_miss_search.observation;
      (** Level, nature, gender, and optional Page 2 stats read from Summary. *)
}
(** Summary Page 1 + Page 2 data read on a non-shiny miss. *)

val read_summary_miss : unit -> summary_miss option
(** From an open Summary Page 1: reads level, species, nature, and gender, then
    turns to Page 2 to read the 6 stats ({!Frlg_text.Summary_stats}). Returns
    [None] if level cannot be read. *)

type target = Rng_miss_searcher.target = {
  seeds : string;
  seed_shift : int;
  seed : int;
  delay_ms : int;
  advance : int;
}
(** The seed table and encounter timing the attempt targeted. *)

(** How the game generates the encounter. *)
type encounter = Rng_miss_searcher.encounter =
  | Method1  (** A stationary Method 1 gift. *)
  | Roamer
      (** A roaming legendary: Method 1 with the roamer's IVs, at level 50. *)
  | Wild of { slots : Frlg_rng.Wild_encounter.slot array; super_rod : bool }
      (** An encounter from the active slot table. *)

type persistence = {
  path : string option;
      (** The calibration file; [None]: the default one
          ({!Frlg_rng.Switch_rng_calibration.default_path}). *)
  console_id : string;
      (** The console the run drives, whose entry the corrections update. *)
  press_sequence : Frlg_rng.Switch_rng_calibration.press_sequence;
      (** The presses the attempt timed, whose in-game offset the corrections
          update; the console's boot offset is shared. *)
  saved_entry : Frlg_rng.Switch_rng_calibration.entry option;
      (** The console's calibration as the run loaded it; [None] when it has
          none. The run starts from its CSF offset ({!saved_csf}) and its misses
          ({!carried_calibrator}). *)
  now_s : float;
      (** When the run loaded it, in Unix seconds
          ({!Frlg_rng.Switch_rng_calibration.wall_clock_s}): the age its misses
          are kept by, and the time the run's misses are recorded at. *)
}
(** Where a Switch run saves its corrections. *)

val saved_csf : persistence option -> float option
(** The sequence's CSF offset as the console's calibration saved it
    ({!Frlg_rng.Switch_rng_calibration.csf_offset}), where the run starts;
    [None] (no persistence, or none saved) starts from the in-game offset's
    parity. A rolling estimate that moves the CSF saves it there. *)

val carried_calibrator :
  persistence option ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  Frlg_rng.Rolling_calibrator.t
(** The rolling window a Switch run starts from: the misses the console's
    calibration kept for the sequence, at the run's first offsets
    ([used_boot_offset_ms], [used_ingame_offset]); empty without persistence. *)

type correction = {
  calibrator : Frlg_rng.Rolling_calibrator.t;
      (** The rolling window the miss joins. *)
  used_boot_offset_ms : int;
      (** The calibrated boot offset, before the seed bump
          ({!attempt_boot_offset_ms}). *)
  used_ingame_offset : int;  (** The in-game offset the attempt used. *)
  used_csf_offset : float;  (** The CSF offset the attempt used. *)
}
(** How a miss changes the existing offsets: it joins the rolling window, which
    rejects outliers. *)

val rolling :
  calibrator:Frlg_rng.Rolling_calibrator.t ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  used_csf_offset:float ->
  correction
(** A {!correction} with the offsets the attempt used; the boot offset is the
    calibrated one, before the seed bump ({!attempt_boot_offset_ms}). *)

val attempt_boot_offset_ms : Frlg_rng.Rolling_calibrator.t -> int -> int
(** The boot offset the next attempt presses with: the calibrated one plus the
    fork's seed bump while misses are uncertain
    ({!Frlg_rng.Rng_uncertain_history.seed_bump_frames}, one frame a row). Pass
    the calibrated one, unbumped, to {!rolling}. *)

(** What one attempt's hits decide ({!Frlg_rng.Rng_uncertain_history.update}).
*)
type decision =
  | Undetermined
      (** More than one state and not forced: refine the reading (a Rare Candy)
          and decide again. *)
  | Decided of
      (Frlg_rng.Rolling_calibrator.t
      * Frlg_rng.Rolling_calibrator.estimate option)
      (** The calibrator after the decision, and the new estimate when hits were
          committed, persisted as {!report_and_calibrate} says. *)

val decide :
  log:(string -> unit) ->
  label:string ->
  ?persistence:persistence ->
  force_finish:bool ->
  correction ->
  Frlg_rng.Rng_miss_search.hit list ->
  decision
(** The fork's [update_history] for one attempt's hits. *)

val search_miss :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  encounter:encounter ->
  target:target ->
  advances_radius:int ->
  Frlg_rng.Rng_miss_search.observation ->
  (Rng_miss_searcher.t
  * Frlg_rng.Rng_miss_search.observation
  * Frlg_rng.Rng_miss_search.hit list)
  option
(** Logs the reading, searches it and logs the miss report: the search, the
    reading as searched ({!Rng_miss_searcher.observed}) and its hits; [None]
    (logged) when the search inputs are missing. *)

val report_and_calibrate :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  encounter:encounter ->
  target:target ->
  ?persistence:persistence ->
  correction ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate option
(** Logs the miss, then {!Frlg_rng.Rng_uncertain_history.update} (forced): an
    ambiguous miss waits in the calibrator; a decided one commits every waiting
    attempt's hit to the window and persists them. The estimate is [None] when
    nothing was committed. [correction] holds unbumped offsets. *)
