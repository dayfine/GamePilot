(** The waits of an RNG attempt, from the target's advances and the
    calibrations: the title screen's (which picks the seed), the continue
    screen's, the Continue-to-Recap screen's (1 advance/frame parity window),
    Teachy TV's and the in-game one (which reaches the advance).

    Port of the timing preparation in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp], its
    Sweet Scent in-game sequence and timing checks in
    [PokemonFRLG_BlindNavigation.cpp], and the frame constants of
    [PokemonFRLG_RngCalibration.h]
    (https://github.com/PokemonAutomation/Arduino-Source). The C++ logs and
    throws; this returns the timings or the C++'s message.

    Where it differs:
    - The C++ has one frame model, the Switch's (59.999977 frames a second, two
      advances per in-game frame, a seed 845 ms after the table's delay).
      {!frame_model} makes it a value, with {!switch} the C++'s and {!mgba}
      measured on mGBA FireRed 1.1 after [backend.reset]: one advance per frame,
      the seed set by the press on the delay's own frame (the mGBA seed table
      holds press times), Sweet Scent's encounter 183 advances before the C++'s
      formula lands without the offset.
    - The C++ applies [csf_offset] to [csf_delay_ms], which sits on the Title /
      Continue screen before pressing [A] on Continue. On Switch hardware,
      shifting [csf_delay_ms] by +1 frame added 0 RNG advances, so it cannot
      flip odd/even advance parity when the overworld advances at 2
      advances/frame. Instead, [csf_offset] shifts [recap_delay_ms] (baseline
      {!recap_base_delay_ms} = 1450 ms, the Continue [A] -> Recap-skip [B]
      window during "Previously on your quest..."), which is a true
      1-advance/frame window in FRLG. *)

type frame_model = {
  frame_duration_ms : float;
      (** One game frame, in ms: 1000/59.999977 on the Switch. *)
  ingame_advances_per_frame : float;
      (** RNG advances per frame in the overworld: 2 on the Switch, as the C++
          divides the in-game advances by 2. *)
  fixed_seed_offset_ms : int;
      (** Added to the title screen's wait: the seed is set this long after the
          seed table's delay (-845 on the Switch). *)
  sweet_scent_advances_offset : int;
      (** Advances Sweet Scent's encounter lands before the target's formula
          says (-352 on the Switch). *)
  gift_advances_offset : int;
      (** Advances a Method 1 gift lands relative to the target's formula
          ([DEFAULT_ADVANCES_OFFSET = 160] on the Switch, 0 on mGBA). *)
  static_advances_offset : int;
      (** Advances a static overworld encounter lands relative to the target's
          formula (160 on the Switch, 0 on mGBA). *)
  super_rod_advances_offset : int;
      (** Advances a Super Rod encounter lands relative to the target's formula:
          the fork's default offset, which its fishing target uses too (160 on
          the Switch; 0 on mGBA, as for the other default-offset targets). *)
}
(** How a machine runs the game: how long a frame lasts and how the RNG advances
    with it. *)

val switch : frame_model
(** The C++'s. *)

val mgba : frame_model
(** mGBA: 59.7275 frames a second, one advance per frame, no seed offset, Sweet
    Scent's offset -183, static encounter offset 0. *)

val continue_screen_frames : int
(** 200: the advances the continue screen is held for. *)

val recap_base_delay_ms : int
(** 1450: the baseline cooldown in ms between pressing [A] on Continue and
    pressing [B] to skip the "Previously on your quest..." Recap screen (from
    [PokemonFRLG_BlindNavigation.cpp]). *)

val sweet_scent_fixed_duration_ms : int
(** 7400: the Sweet Scent presses' own share of the in-game wait, in ms. *)

val gift_min_wait_ms : int
(** 2000: the least in-game wait a gift target leaves after its fixed presses,
    the time between selecting the prize and the claim's A for the YES/NO to
    show. The C++ asks only 300 ms (its press gap); a claim's A that soon was
    lost on the console. *)

val gift_fixed_duration_ms : int
(** 8200: the Game Corner prize-claim presses' own share of the in-game wait, in
    ms (the Game Corner collection's fixed duration in
    [PokemonFRLG_BlindNavigation.cpp]). *)

val static_fixed_duration_ms : int
(** 5000: the static encounter's own share of the in-game wait, in ms (4000 ms
    save load + recap and 1000 ms opening and closing the Start menu). *)

val snorlax_fixed_duration_ms : int
(** 15700: the Poké Flute Snorlax encounter's own share of the in-game wait, in
    ms, as [PokemonFRLG_BlindNavigation.cpp] fixes it: 4000 ms save load +
    recap, 1500 ms talking, 10000 ms for YES and the Poké Flute tune, and 200 ms
    for the press on "woke up!". *)

val super_rod_fixed_duration_ms : int
(** 4200: the fork's fixed fishing duration, the 4000 ms of loading the save and
    the recap and the 200 ms cast press. *)

val super_rod_max_rng_wait_ms : int
(** 1000: the longest wait before the cast (50 ms times 0 to 20), taken out of
    the in-game wait. *)

type calibrations = {
  seed_offset : int;
      (** Frames added to the title screen's wait, to hit the target seed. *)
  csf_offset : float;
      (** Frames added to {!recap_delay_ms} (the 1-advance/frame Continue ->
          Recap window between Continue [A] and Recap-skip [B]), in halves as
          the fork's calibration bumps it. Used to flip odd/even advance parity
          on 2-advance/frame consoles such as Switch. *)
  ingame_offset : float;
      (** Advances added to the in-game wait, to hit the target advance: the
          C++'s [ingame_offset], the total advance calibration less
          [csf_offset], so a half [csf_offset] leaves a half here. *)
}
(** One console's corrections to the computed waits, found by calibrating it
    against the seeds and advances it actually hits. *)

val no_calibrations : calibrations
(** Every offset 0: an uncalibrated console. *)

type t = {
  seed_delay_ms : int;
      (** How long the title screen is held before the press that sets the seed.
      *)
  csf_delay_ms : int;
      (** How long the continue screen is held before pressing [A] to load the
          save (fixed at {!continue_screen_frames} frames; does not include
          [csf_offset]). *)
  recap_delay_ms : int;
      (** How long to wait between pressing [A] on Continue and pressing [B] to
          skip the Recap screen ({!recap_base_delay_ms} shifted by [csf_offset]
          frames, rounded to the nearest millisecond). *)
  teachy_delay_ms : int;
      (** How long Teachy TV plays, advancing the RNG fast; 0 without it. *)
  ingame_delay_ms : int;
      (** How long to wait in the overworld before Sweet Scent, so its encounter
          lands on the target advance. *)
}
(** The waits of one attempt, in ms. *)

val total_delay_ms : t -> int
(** Total attempt delay in ms:
    [seed_delay_ms + csf_delay_ms + (recap_delay_ms - recap_base_delay_ms) +
     teachy_delay_ms + ingame_delay_ms]. The baseline {!recap_base_delay_ms} is
    already accounted for inside [ingame_delay_ms]'s fixed duration. *)

val sweet_scent :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Sweet Scent target: [seed_delay_ms] is the seed table's
    delay, [advances] the target's (the continue screen's 200 included). Error
    when a wait comes out negative or under the C++'s minimums (continue screen
    3200 ms, title screen 29650 ms, room for the Sweet Scent presses). *)

val gift :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Method 1 gift target (such as a Celadon Game Corner prize):
    same title-screen and continue-screen timing as {!sweet_scent}, without the
    Sweet Scent advance offset and checked against {!gift_fixed_duration_ms}
    plus {!gift_min_wait_ms}. *)

val gift_sequence :
  fixed_duration_ms:int ->
  min_wait_ms:int ->
  label:string ->
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Method 1 gift received through another dialog than the Game
    Corner's: {!gift}'s timing (its [gift_advances_offset] included), checked
    against the dialog's own [fixed_duration_ms] plus [min_wait_ms] ([label]
    names the presses in the error), as [PokemonFRLG_BlindNavigation.cpp] times
    each gift by its own fixed duration. {!gift} is this with the Game Corner's.
*)

val static :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Method 1 static overworld encounter (such as Zapdos,
    Articuno, Moltres, or Electrode): same title-screen and continue-screen
    timing as {!sweet_scent}, using [static_advances_offset] and checked against
    {!static_fixed_duration_ms} with zero extra minimum wait, matching
    [PokemonFRLG_BlindNavigation.cpp]. *)

val snorlax :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Method 1 Snorlax woken by the Poké Flute (Route 12 or Route
    16): {!static}'s timing with [static_advances_offset] (the advances every
    target but Sweet Scent's lands after its formula), checked against
    {!snorlax_fixed_duration_ms} plus the 300 ms the C++ keeps between two
    presses, so the in-game wait is at least 16000 ms, as
    [PokemonFRLG_BlindNavigation.cpp] times the Snorlax. *)

val super_rod :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Super Rod target, as [PokemonFRLG_BlindNavigation.cpp]'s
    fishing target: [super_rod_advances_offset], and an in-game wait of at least
    {!super_rod_fixed_duration_ms} plus {!super_rod_max_rng_wait_ms} plus the
    300 ms the C++ keeps between two presses. [ingame_delay_ms] runs from the
    Continue A to the A on "A POKeMON's on the hook!". *)
