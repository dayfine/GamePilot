(** The roamer search's rounds ({!Roamer_search}, walked by {!Roamer_walk}):
    through Route 7's east gate and back, up into the grass, a spin of
    {!spin_checks} turns, back down to the gate. The warp back onto Route 7
    sends the roamer to a random route set's first map (pokefirered
    [RoamerMoveToOtherLocationSet]), Route 7 one time in 24. Not in the fork,
    which flies to Pallet Town every fifth turn. *)

val roamer_per_check : float
(** [q], 5.25%: Route 7's land rate (21 x 16 in 1600) times a quarter for the
    roamer when it is there. *)

val cooldown_checks : int
(** 5: the spin's first checks that seldom start a battle, the cooldown after
    the warp loaded Route 7 (six checks, one of them the walk's step into the
    grass). *)

val check_ms : int
(** 183: one turn of the spin, a 33 ms tap and 150 ms release (the fork's). *)

val round_ms : int
(** 10000: a gate round less its spin, estimated from its taps and two warps. *)

val fly_round_ms : int
(** 47500: a Fly cycle less its spin (45.5 s for the Fly, Repel and walk on the
    console, and the step up). *)

val find_chance : q:float -> cooldown:int -> int -> float
(** The chance a spin of [n] checks finds the roamer when it is on the route: 1
    \- (1 - q)^(n - cooldown). *)

val find_rate :
  q:float -> cooldown:int -> check_ms:int -> round_ms:int -> int -> float
(** {!find_chance} per ms of the round. The chance the roamer is on Route 7 (1
    in 24 after the warp) is alike for every spin length, so it is left out. *)

val best_checks : round_ms:int -> int
(** The spin length from 1 to 200 checks with the highest {!find_rate} at the
    numbers above. *)

val spin_checks : int
(** 40 turns (7.3 s): {!best_checks} is 38 for a gate round, and 30 to 44 come
    within 3% of it. A 4 s spin (22 turns) would get 87%. *)

val max_rounds : int
(** 300 rounds of about 17 s, near the fork's 250 turns of 8 s with a Fly every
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
    inside the gate until its box shows, so it never stops a walk. *)

val burn_limit : repel -> int
(** Steps spent inside at most waiting for the box: those left and a margin for
    the count's error; none when the steps left are not known. *)
