(** The roamer search's rounds ({!Roamer_search}, walked by {!Roamer_door}): out
    of the rival's house in Pallet Town, up into Route 1's grass, a spin of
    {!spin_checks} turns, back into the house. The two door warps send the
    roamer to a random route set's first map and the walk across into Route 1
    moves it on to a neighbour, as a Fly and the walk do. Not in the fork, which
    flies back every fifth turn and walks across the border between. *)

val roamer_per_check : float
(** [q], 5.25%: Route 1's land rate (21 x 16 in 1600) times a quarter for the
    roamer when it is there. *)

val cooldown_checks : int
(** 4: the spin's first checks that seldom start a battle, the cooldown after
    the walk into Route 1 loaded its map (six checks, two of them the walk's
    steps into the grass). *)

val check_ms : int
(** 183: one turn of the spin, a 33 ms tap and 150 ms release (the fork's). *)

val round_ms : int
(** 15000: a door round less its spin, estimated from its taps and two warps. *)

val fly_round_ms : int
(** 47500: a Fly cycle less its spin (45.5 s for the Fly, Repel and walk on the
    console, and the step up). *)

val find_chance : q:float -> cooldown:int -> int -> float
(** The chance a spin of [n] checks finds the roamer when it is on Route 1: 1 -
    (1 - q)^(n - cooldown). *)

val find_rate :
  q:float -> cooldown:int -> check_ms:int -> round_ms:int -> int -> float
(** {!find_chance} per ms of the round. The chance the roamer is on Route 1
    (about 5% after the warps and the walk) is alike for every spin length, so
    it is left out. *)

val best_checks : round_ms:int -> int
(** The spin length from 1 to 200 checks with the highest {!find_rate} at the
    numbers above. *)

val spin_checks : int
(** 40 turns (7.3 s): {!best_checks} is 42 for a door round, and 30 to 58 come
    within 5% of it. A 4 s spin (22 turns) would get 85%. *)

val max_rounds : int
(** 250 rounds of about 22 s, near the fork's 250 turns of 8 s with a Fly every
    fifth. *)

val repel_steps : string -> int option
(** Steps a Repel lasts by its slug: 100, 200 for a Super Repel, 250 for a Max
    Repel; none for another item. *)

(** The Repel's steps left, as the rounds count them. *)
type repel =
  | No_repel  (** The search uses none. *)
  | Unknown  (** Its steps left are not known. *)
  | Left of int
      (** At least this many steps left: the steps walked are counted high. *)

val used : string option -> repel
(** After {!Roamer_travel.use_repel}: [Left] the steps of the Repel used,
    [No_repel] for none. *)

val spend : repel -> int -> repel
(** After walking that many steps. *)

val burn_first : repel -> round_steps:int -> bool
(** Whether the Repel would wear off within a round's walk: then steps are spent
    inside the house until its box shows, so it never stops a walk. *)

val burn_limit : repel -> int
(** Steps spent inside at most waiting for the box: those left and a margin for
    the count's error; none when the steps left are not known. *)
