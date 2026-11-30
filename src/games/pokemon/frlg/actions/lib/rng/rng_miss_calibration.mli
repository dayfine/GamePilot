(** Live RNG miss-distance reporting and Switch timing auto-calibration shared
    by {!Gift_rng} and {!Wild_rng}.

    On a non-shiny Summary observation, looks up the species in
    {!Frlg_rng.Base_stats}, searches nearby seeds and advances with
    {!Frlg_rng.Rng_miss_search.search_method1} (gifts) or
    {!Frlg_rng.Rng_miss_search.search_wild} (wild encounters), logs the observed
    Pokémon and miss report, and optionally persists the
    [(boot_delta_ms, ingame_delta)] correction via
    {!Frlg_rng.Switch_rng_calibration.record_timing_miss}. *)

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

type target = {
  seeds : string;
  seed_shift : int;
  seed : int;
  delay_ms : int;
  advance : int;
}
(** The seed table and encounter timing the attempt targeted. *)

(** How the game generates the encounter. *)
type encounter =
  | Method1  (** A stationary Method 1 gift. *)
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
  saved_csf_offset : float option;
      (** The sequence's CSF offset as the console's calibration saved it
          ({!Frlg_rng.Switch_rng_calibration.csf_offset}), where the run starts;
          [None] starts from the in-game offset's parity. A rolling estimate
          that moves the CSF saves it there. *)
}
(** Where a Switch run saves its corrections. *)

val saved_csf : persistence option -> float option
(** [saved_csf_offset] of a Switch run's persistence; [None] without one. *)

type correction = {
  calibrator : Frlg_rng.Rolling_calibrator.t;
      (** The rolling window the miss joins. *)
  used_boot_offset_ms : int;  (** The boot offset the attempt used. *)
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
(** A {!correction} with the offsets the attempt used. *)

val report_and_calibrate :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  encounter:encounter ->
  target:target ->
  ?persistence:persistence ->
  correction ->
  Frlg_rng.Rng_miss_search.observation ->
  (Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate) option
(** Logs the observation and miss report. Uses the closest hit to correct the
    timing, optionally persisting the resulting change. Returns [None] when no
    hit is found or the rolling correction rejects the hit as an outlier. *)
