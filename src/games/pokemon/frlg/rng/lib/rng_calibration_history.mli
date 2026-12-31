(** The fork's in-memory calibration history: the states recent attempts hit,
    each with its calibrations, and the next attempt's calibrations from them.

    Port of [have_hit_target], [apply_seed_bump], [get_advances_radius],
    [get_seed_calibration_frames], [get_advances_calibration],
    [get_calibrations], [update_history] and [all_equal] from
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp], C++
    arithmetic kept. Differs: the histories are returned values. *)

type calibrations = Rng_timings.calibrations
(** The fork's [RngCalibrations]: seed, continue-screen and in-game offsets, in
    frames and advances. *)

type state = { seed : int; advance : int }
(** The [AdvRngState] fields the history reads: a hit's initial seed and
    advance. *)

val state_of : Rng_state.t -> state
(** A search hit's seed and advance. *)

type uncertain = { attempts : (calibrations * state list) list }
(** [RngUncertainHistory]: attempts whose hits did not settle on one advance,
    oldest first, each with the calibrations it was timed with. *)

type t = { entries : (calibrations * state) list }
(** [RngCalibrationHistory]: one decided hit per attempt, oldest first. *)

val empty_uncertain : uncertain
(** No uncertain attempt. *)

val empty : t
(** No decided hit. *)

val have_hit_target : seed:int -> advance:int -> state -> bool
(** [have_hit_target]: the hit is on the target seed and advance. *)

val apply_seed_bump : calibrations -> uncertain -> calibrations
(** [apply_seed_bump]: the seed offset moved by 0, +1, -1, +2, -2 frames, by the
    uncertain attempts' count modulo 5, to land on a different seed. *)

val advances_radius : t -> initial:int -> int
(** [get_advances_radius]: [initial] halved once per decided hit, at least 4. *)

val seed_calibration_frames :
  t -> seed_values:int list -> seed_position:int -> float
(** [get_seed_calibration_frames]: the average, over hits on a seed of
    [seed_values], of the hit's distance in rows from [seed_position] plus the
    seed offset it was timed with; 0 with none. *)

val advances_calibration : t -> advances:int -> float
(** [get_advances_calibration]: the average of each hit's in-game plus CSF
    offset moved by how far it landed from [advances]; 0 with none. *)

val wrap_csf_offset : float -> float
(** Remainder modulo 2 frames, keeping the dividend's sign. *)

val next_csf : used_csf_offset:float -> advance_delta:int -> float
(** Moves [used_csf_offset] half a frame against a [±1] advance miss, wrapped
    with {!wrap_csf_offset}; leaves any other miss unchanged. *)

val calibrations_of :
  t ->
  seed_values:int list ->
  seed_position:int ->
  advances:int ->
  csf_first:bool ->
  calibrations
(** [get_calibrations]: the seed offset from {!seed_calibration_frames}; the
    last hit's CSF and in-game offsets kept when it hit [advances], its CSF
    nudged half a frame toward it when 1 off, else the in-game offset moved
    (with [csf_first], the CSF first, modulo 2). All 0 with no hits. *)

val all_equal : state list -> bool
(** [all_equal]: every hit on one seed and advance (fewer than two: [true]). *)

type update = { finished : bool; uncertain : uncertain; history : t }
(** What {!update} returns: the C++'s return value and its two histories. *)

val update :
  ?history_settles_ties:bool ->
  ?attempts_settle_ties:bool ->
  log:(string -> unit) ->
  uncertain ->
  t ->
  max_length:int ->
  calibrations ->
  max_advance_possibilities:int ->
  advance_radius:int ->
  force_finish:bool ->
  state list ->
  update
(** [update_history]: the advance the uncertain attempts agree on most picks
    each attempt's nearest hit into the history (newest [max_length] kept), once
    few enough hits differ. On a tie, [history_settles_ties] asks the resolved
    hits, then [attempts_settle_ties] every attempt's own advances. *)
