(** The dialog a Method 1 gift is received through, and its blind presses after
    the save loads: from the first A to the timed A that the gift's Pokémon is
    made on ([givemon] in pret's map scripts), with each dialog's own fixed
    duration and in-game timing.

    Ported from the gift collections of
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp]
    (https://github.com/PokemonAutomation/Arduino-Source): the Game Corner's,
    the Saffron Dojo's, the fossils', Eevee's and Lapras's (its count of pages
    for every language but French), their presses, waits and fixed durations.

    GamePilot's own: before a dialog's first A, up to 5 s for the save's recap
    to end, taken from the wait before the timed A (a long recap ate the talk's
    A on the console, 22-switch-dratini, 2026-11-30); and a dialog that ends on
    printed text keeps {!Frlg_rng.Rng_timings.gift_min_wait_ms} (2 s) before the
    timed A where the C++ keeps 300 ms, as the Game Corner's lost A taught.
    Eevee's has no text before its A and keeps the C++'s 0. *)

(** How the gift is received, as pret's scripts give it. *)
type t =
  | Prize_counter
      (** Celadon Game Corner prize clerk: talk, the greeting, the prize list
          scrolled to the prize's row, select, and YES on "So, you want ...?".
      *)
  | Dojo_ball
      (** Saffron City Dojo's Hitmonlee or Hitmonchan ball
          ([SaffronCity_Dojo_EventScript_HitmonchanBall]): talk to the ball, and
          YES on "You want the ...?"; [givemon] follows the YES. *)
  | Fossil_scientist
      (** Cinnabar Lab's fossil scientist once the fossil is revived
          ([CinnabarIsland_PokemonLab_ExperimentRoom_EventScript_GiveOmanyte]):
          talk, A on "You late. Where were you?", and the A that closes "Your
          fossil is back to life!"; [givemon] follows it. *)
  | Eevee_ball
      (** The Eevee ball in the Celadon Condominiums roof room: [givemon] as
          soon as the ball is talked to. *)
  | Lapras_gift
      (** The Silph Co. 7F employee ([SilphCo_7F_EventScript_LaprasGuy]): talk,
          two pages, and the A that closes the last; [givemon] follows it. *)

val to_string : t -> string
(** ["prize_counter"], ["dojo_ball"], ["fossil_scientist"], ["eevee_ball"],
    ["lapras_gift"]: the plan's [dialog] values. *)

val of_string : string -> t option
(** The dialog a plan's [dialog] names; [None] for any other word. *)

val fixed_duration_ms : t -> int
(** The dialog's own share of the in-game wait, in ms: the 4000 ms of loading
    the save and the recap, its dialog presses, and the timed A's hold (8200 for
    {!Prize_counter}, as the C++ has it). *)

val min_wait_ms : t -> int
(** The least wait left before the timed A after the fixed presses. *)

val mash_ms : t -> int
(** How long B is mashed after the timed A to decline the nickname (and, for
    Lapras, end the employee's dialog). *)

val timing :
  t ->
  Frlg_rng.Rng_timings.frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  Frlg_rng.Rng_timings.calibrations ->
  (Frlg_rng.Rng_timings.t, string) result
(** The in-game timing of the dialog: {!Frlg_rng.Rng_timings.gift} for
    {!Prize_counter}, {!Frlg_rng.Rng_timings.gift_sequence} with
    {!fixed_duration_ms} and {!min_wait_ms} for the others. *)

val presses : t -> prize_row:int -> Frlg_rng.Rng_timings.t -> Wire.command list
(** After the title presses: the recap's lead, the dialog's A presses (200 ms,
    then 1300 ms), the wait (an A's release, or Eevee's plain wait), and the
    timed A, released for the C++'s time. [prize_row] is the Game Corner list's
    row, read by {!Prize_counter} only. *)

val press_sequence : t -> Frlg_rng.Switch_rng_calibration.press_sequence
(** The calibration's press sequence for the dialog, whose in-game offset a miss
    corrects: [Gift] (the stored ["gift"]) for {!Prize_counter}, and one of its
    own for each other dialog, which starts from the prize counter's. *)
