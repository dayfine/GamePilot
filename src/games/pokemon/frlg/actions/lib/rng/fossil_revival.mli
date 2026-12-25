(** Cinnabar Lab's fossil revival before a fossil's gift RNG (the
    ["revive_fossil"] game action): the fossil handed to the doctor, out of the
    door and back in (the hall readies the revived Pokémon), and the doctor
    faced again where he cannot walk off, ready for the save the gift RNG boots.

    GamePilot's own, from pret's scripts (pokefirered
    [CinnabarIsland_PokemonLab_ExperimentRoom/scripts.inc] and
    [CinnabarIsland_PokemonLab_Entrance]'s [OnTransition]). The doctor is back
    at his desk each time the room loads, so each approach starts from the door.
*)

val fossil_of : string -> string option
(** The bag item a fossil gift is revived from: ["helix-fossil"] for
    ["omanyte"], ["dome-fossil"] for ["kabuto"], ["old-amber"] for
    ["aerodactyl"]; [None] for any other species. *)

val mt_moon_fossils : string list
(** ["helix-fossil"; "dome-fossil"]: the fossils the doctor's list shows above
    the Old Amber. *)

val choice_row : fossil:string -> mt_moon_fossil_held:bool -> int
(** The fossil's row in the doctor's list (from 0): a Mt. Moon fossil is always
    first; the Old Amber is second when a Mt. Moon fossil is held too, else
    first ([MULTICHOICE_HELIX_AMBER], [MULTICHOICE_AMBER]). *)

val skip_condition : string
(** ["target_not_fossil"]: the [skip_if] condition that holds when not
    {!is_fossil_target}, on the [frlg.gift_rng] events that revive a fossil. *)

val is_fossil_target : Run_options.t -> bool
(** Whether the run's [target] option names a fossil gift ({!Gift_targets} with
    the {!Gift_dialog.Fossil_scientist} dialog); [false] when it names none. *)

type game_steps = {
  fossil_count : string -> int option;
      (** The bag's count of an item; [None] when it did not read. *)
  door_round_trip : unit -> unit;
      (** From the mat inside the room's door: out through it to the lab's hall
          and back in onto the mat. *)
  to_doctor : unit -> unit;
      (** From the mat, to the tile west of the doctor's desk, facing it. *)
  doctor_talks : unit -> bool;
      (** A: whether the doctor's first page shows (he was at his desk). *)
  hand_over : row:int -> unit;
      (** Through his pages to his list, the fossil's row, YES to reviving it,
          and his text settled. *)
  back_to_mat : unit -> unit;
      (** From west of the desk, back onto the mat inside the door. *)
  hold_doctor : unit -> bool;
      (** From west of the desk: the doctor shut in north of the player, faced
          ({!Doctor_hold.hold}). *)
  log : string -> unit;  (** Logs progress messages. *)
}
(** What {!run} reads and does in the game. *)

(** How {!run} ended. *)
type end_ =
  | Revived  (** Handed over, out and back, facing the doctor, shut in. *)
  | Already_handed_over
      (** No fossil in the bag: taken as handed over already (a save made facing
          the doctor after the walk), and nothing pressed. *)
  | Count_unread  (** A bag count did not read. *)
  | Doctor_not_found
      (** The doctor was not at his desk after {!max_tries} approaches. *)
  | Doctor_not_held
      (** Handed over, but the doctor was not shut in ({!Doctor_hold}). *)

val max_tries : int
(** Approaches to the doctor before {!Doctor_not_found}: 3. *)

val run : game_steps -> fossil:string -> end_
(** From the mat inside the experiment room's door, the fossil [fossil] in the
    bag: the bag read; each approach goes out and back in (the doctor back at
    his desk), to him, and A; on his page, the hand-over, back to the mat, out
    and back in (the fossil revived), to him again, and he is shut in. *)

val failure_code : end_ -> string option
(** [None] for {!Revived} and {!Already_handed_over}; a short code for the
    others. *)
