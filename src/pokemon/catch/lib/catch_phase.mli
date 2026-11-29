(** The phase of a catch, and what each phase lets the policy do.

    A catch goes [Weaken] (the foe's HP is above the target and a False Swiper
    or heavy chipper can still bring it down), then [Status] (low enough, but
    the foe shows no status and a status move is configured), then [Throw] (low
    and statused, or nothing left to do but throw). The phase is read from the
    battle at every action menu (the foe's HP and status, balls thrown, fainted
    slots), never carried over, so a catcher restarted mid-battle lands in the
    right one, and a foe that heals or loses its status goes back a phase.

    In [Throw] the only moves are the wall's heal move: balls, heals and
    switches, never an attack, False Swipe, setup or status move. In [Status],
    status moves and the wall's heal move. [Weaken] allows every role's move.
    Console A, 2026-11-29: a paralysed Latios at 1 HP was knocked out by a
    Discharge; in [Throw] no move could have been chosen. *)

(** The phase a catch is in at an action menu. *)
type t =
  | Weaken  (** The foe is above the HP target and something can chip it. *)
  | Status  (** The foe is low but shows no status; a status move is set. *)
  | Throw  (** The foe is low and statused (or nothing else applies). *)

val describe : t -> string
(** The phase's name for logs. *)

val of_state : Catch_state.policy -> Catch_state.t -> t
(** The phase the observed battle is in. *)

val hp_threshold : Catch_state.policy -> Catch_state.t -> float
(** The foe HP ratio above which chipping runs: [foe_hp_target] before the first
    ball, [foe_hp_rechip] after. *)

val allows :
  Catch_state.policy -> Catch_state.t -> t -> Catch_state.command -> bool
(** Whether [phase] allows the command: balls, heals (items or the wall's heal
    move), switches and pauses always; any other move only as above. *)
