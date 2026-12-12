(** The roamer search's rounds ({!Roamer_search}): a step up across the Pallet
    Town / Route 1 border into the grass, a spin of {!spin_checks} turns, a step
    back down. Each map change moves the roamer (FireRed's [RoamerMove] on a
    walk across a map connection: to a route next to its own, one time in 16 to
    a random one), so the rounds need no Fly. Only the two steps spend Repel
    steps (turning in place takes none), so a Repel is renewed when its "wore
    off" box shows, and the Fly is kept to recover a lost player. Not in the
    fork, which spins 8 s and flies back to Pallet Town every fifth turn.

    The spin's length: per round the chance of a find is P(the roamer is on
    Route 1) x (1 - (1 - q)^n) for [n] grass checks at [q] each, at a cost of n
    x {!check_ms} + {!cross_ms}. P cancels out, so [n] maximises {!find_rate}.
*)

val roamer_per_check : float
(** [q], about 3%: a grass check's battle chance at Route 1's land rate (about
    12%), times a quarter for the roamer when it is there. *)

val check_ms : int
(** 183: one turn of the spin, a 33 ms tap and 150 ms release (the fork's). *)

val cross_ms : int
(** 1230: a step down and a step up, 200 ms held and 400 ms released each, with
    their screen reads (2.08 s with the fork's 800 ms release, measured on the
    console's wire log). *)

val find_rate : q:float -> check_ms:int -> cross_ms:int -> int -> float
(** A round's chance of a find per ms, P(present) left out, for a spin of [n]
    checks. *)

val best_checks : q:float -> check_ms:int -> cross_ms:int -> int
(** The [n] from 1 to 120 with the highest {!find_rate}. *)

val spin_checks : int
(** 20 turns (3.7 s, ten right-left pairs): {!best_checks} is 19 at the numbers
    above, and 15 to 25 come within 2% of it. The fork's 8 s spin (42 turns)
    would get 86% of the rate. *)

val max_rounds : int
(** 1000 rounds of about 4.9 s, near the fork's 250 turns of 8 s with a Fly
    every fifth. *)

val repel_steps : string -> int option
(** Steps a Repel lasts by its slug: 100, 200 for a Super Repel, 250 for a Max
    Repel; none for another item. *)

val lost_after : string list -> int option
(** Steps after a Repel's use past which a missing "wore off" box means the
    steps are not being taken: the longest of these Repels and some slack. None
    with no Repel, so no such check. *)

(** What the screen shows after a step or a walk. *)
type seen =
  | Clear  (** No box on screen. *)
  | Box  (** A box: on the border, the Repel's "wore off" line. *)

(** What a round does after a border step. *)
type next =
  | Go_on  (** On with the round. *)
  | Renew_repel  (** Close the box and use a Repel. *)
  | Fly_back  (** Lost: Fly to Pallet Town and walk back to the border. *)

val after_step : lost_after:int option -> steps:int -> seen -> next
(** After a border step, [steps] counted since the last Repel: a box renews it;
    past [lost_after] with none, the player is taken for lost. *)

val max_arrivals : int
(** 3 walks from Pallet Town's Fly spot in a row. *)

(** What follows the walk from Pallet Town's Fly spot. *)
type arrival =
  | Arrived  (** At the border, no box. *)
  | Fly_again  (** A box stopped the walk short: renew, Fly and walk again. *)
  | Give_up  (** {!max_arrivals} walks stopped short. *)

val after_arrival : tries:int -> seen -> arrival
(** After the walk to the border, [tries] walks stopped short before it. A box
    there is a Repel that wore off on the way, which stops the walk two tiles
    short of the grass, where no spin finds a battle. *)
