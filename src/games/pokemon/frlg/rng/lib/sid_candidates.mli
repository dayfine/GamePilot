(** The SID Finder's numbers: how long to wait before the new game's last A so
    the trainer IDs are drawn at a target advance, and the SIDs the advances
    around it give the TID read off the Trainer Card.

    Port of the timing and the candidate list in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_SidHelper.cpp]; English
    only, on the Switch's frame (the [.ml] says how). *)

val min_target_advances : int
(** 2275: the fork's least target, the advances the name screen's presses take
    already. *)

val max_target_advances : int
(** 99999: GamePilot's own bound (the fork has none), about 14 minutes of wait.
*)

val default_target_advances : int
(** 3001, the fork's default. *)

val min_candidates : int
(** 1. *)

val max_candidates : int
(** 11. *)

val default_candidates : int
(** 5. *)

val final_text_frames : int
(** 249: the frames the English "...about to unfold!" text takes after the timed
    A, as the fork's. *)

val fixed_advances_offset : int
(** 7: advances the fork measured between its formula and the SID drawn (by
    experiment). *)

val name_screen_fixed_ms : int
(** 13700: the name screen's presses' share of the wait, from the OK's A to the
    timed A's hold (2000 + 2500 + 1250 + 1750 + 500 + 1250 + 1750 + 2500 + 200
    ms). *)

val check_target : int -> (unit, string) result
(** The target is odd (advances pass 2 by 2) and from {!min_target_advances} to
    {!max_target_advances}. *)

val sid_delay_ms : target_advances:int -> int
(** From the OK's A to the timed A's release:
    [(target - 2 * final_text_frames + fixed_advances_offset) * frame / 2] ms,
    truncated (20916 for 3001). *)

val timed_wait_ms : target_advances:int -> int
(** {!sid_delay_ms} less {!name_screen_fixed_ms}, at least 0: the timed A's
    release. *)

type candidate = {
  advance : int;  (** The advance the SID would be drawn at. *)
  sid : int;  (** The SID: the high half of that advance's first state. *)
}
(** One SID the TID's advance may have given. *)

val candidates : tid:int -> target_advances:int -> count:int -> candidate list
(** [count] advances 2 apart, centred on the target (from
    [target + 2 * (-count / 2)]), each with its SID: the LCG seeded with the TID
    ({!Rng_state.of_seed}), [s0 lsr 16]. *)

val describe : candidate -> string
(** ["3001 Advances: 12345"], as the fork's notification lists them. *)
