(** The waits of an RNG attempt (title screen, continue screen, recap, Teachy
    TV, in-game), from the target's advances and the calibrations.

    Port of the timing preparation in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.{h,cpp}]
    and the checks in [PokemonFRLG_BlindNavigation.cpp]. Where it differs: the
    frame model is a value ({!switch}, the C++'s, or {!mgba}), and [csf_offset]
    shifts the recap's wait, not the continue screen's, so it can flip the
    advance's parity. *)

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
  egg_held_advances_offset : int;
      (** The Day Care held step's: the fork's 135 on the Switch, 0 on mGBA
          (unknown there). *)
  egg_pickup_advances_offset : int;
      (** The Day Care egg pickup's: the fork's -246 on the Switch, 0 on mGBA
          (unknown there). *)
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

val safari_sweet_scent_fixed_duration_ms : int
(** 7900: the Sweet Scent presses' own share of the in-game wait in the Safari
    Zone, whose Start menu has RETIRE above the POKéDEX (one press more). *)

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

val hooh_fixed_duration_ms : int
(** 4000: Ho-Oh's own share of the in-game wait, in ms: the save load and recap
    only, as [PokemonFRLG_BlindNavigation.cpp]'s HOOH_FIXED_DURATION. *)

val mewtwo_fixed_duration_ms : int
(** 4200: Mewtwo's own share of the in-game wait, in ms: the save load and recap
    and the 200 ms talk press, as in [PokemonFRLG_BlindNavigation.cpp]. *)

val super_rod_fixed_duration_ms : int
(** 4200: the fork's fixed fishing duration, the 4000 ms of loading the save and
    the recap and the 200 ms cast press. *)

val roamer_fixed_duration_ms : int
(** 26700: Celio's lines from the Sapphire to the timed A and its hold, in ms,
    in the English game (the Japanese and Spanish ones have extra lines, left
    out). *)

val egg_held_fixed_duration_ms : int
(** 4000: the Day Care held step's own share of the in-game wait, in ms: the
    save load and recap only (the fork's). *)

val egg_pickup_fixed_duration_ms : int
(** 12000: the Day Care egg pickup's own share of the in-game wait, in ms (the
    fork's: load, Start menu, five lines, the YES). *)

val super_rod_max_rng_wait_ms : int
(** 1000: the longest wait before the cast (50 ms times 0 to 20), taken out of
    the in-game wait. *)

type calibrations = {
  seed_offset : float;
      (** Frames added to the title screen's wait, to hit the target seed: a
          [double] in the C++, as a calibration history averages it. *)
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

val safari_sweet_scent :
  route_ms:int ->
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Safari Zone Sweet Scent target: {!sweet_scent}'s timing,
    checked against [route_ms] (the gate's dialog and the walk,
    [Frlg_actions.Safari_zone_presses.duration_ms]) plus
    {!safari_sweet_scent_fixed_duration_ms} and the C++'s 300 ms press gap. *)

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
(** The waits for a Method 1 gift received through any dialog: {!gift}'s timing,
    checked against the dialog's own [fixed_duration_ms] plus [min_wait_ms]
    ([label] names the presses in the error). {!gift} is this with the Game
    Corner's. *)

val static :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Method 1 static overworld encounter: {!sweet_scent}'s timing
    with [static_advances_offset], checked against {!static_fixed_duration_ms}
    with no extra minimum wait. *)

val snorlax :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Method 1 Snorlax woken by the Poké Flute: {!static}'s
    timing, checked against {!snorlax_fixed_duration_ms} plus the C++'s 300 ms
    press gap (an in-game wait of at least 16000 ms). *)

val hooh :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for Ho-Oh on Navel Rock's summit, started by a step: {!static}'s
    advances offset (the fork's DEFAULT_ADVANCES_OFFSET for both), checked
    against {!hooh_fixed_duration_ms} with no extra minimum wait. *)

val mewtwo :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for Mewtwo in Cerulean Cave, whose battle the A on its cry line
    starts: {!static}'s advances offset, checked against
    {!mewtwo_fixed_duration_ms} plus the C++'s 300 ms press gap. *)

val super_rod :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for a Super Rod target: [super_rod_advances_offset], and an
    in-game wait of at least {!super_rod_fixed_duration_ms} plus
    {!super_rod_max_rng_wait_ms} plus the C++'s 300 ms press gap, from the
    Continue A to the A on "on the hook!". *)

val roamer :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for the roaming legendary Celio releases when he is given the
    Sapphire: {!static}'s advances offset, and an in-game wait of at least
    {!roamer_fixed_duration_ms} plus a 300 ms press gap. *)

val egg_held :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for the step that makes a Day Care egg at the held advance (the
    fork's held-egg target in [PokemonFRLG_BlindNavigation.cpp]):
    [egg_held_advances_offset] and {!egg_held_fixed_duration_ms}, no extra
    minimum wait. *)

val egg_pickup :
  frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  calibrations ->
  (t, string) result
(** The waits for the Day Care man's egg at the pickup advance (the fork's
    pickup target): [egg_pickup_advances_offset] and
    {!egg_pickup_fixed_duration_ms}. *)
