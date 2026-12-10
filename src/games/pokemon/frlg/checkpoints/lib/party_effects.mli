(** What a passed FireRed checkpoint did to the party's first members, so a
    party read before it can stand for the party after it (the console's party
    cache). Each event's change is known only as far as its plan says; any
    change not accounted for drops the member it may touch and every member
    after it. GamePilot's own. *)

(** What one event may do to the members the cache holds. *)
type change =
  | Keeps  (** Nothing: menus, walks that flee, talks, catches, withdraws. *)
  | Battles
      (** A fought battle: a member below Lv 100 may level and learn a move. *)
  | Removes of int list  (** These slots leave together, later ones move up. *)
  | Swaps of int * int  (** These two slots trade places. *)
  | From_slot of int  (** This slot and every later one may change. *)
  | From_species of string
      (** The first member of this species and every later one may change. *)
  | Unknown  (** Anything: no member is known after it. *)

val maximum_level : int
(** 100: a member at this level gains no level and so learns no move. *)

val of_event : options:Run_options.t -> Pokemon_engine.Plan.event -> change list
(** The changes of one event, in order. A [skip_if] event's exact changes
    ([Removes], [Swaps]) turn into [From_slot]: it may or may not have run. *)

val apply : Room_policy.member list -> change -> Room_policy.member list
(** The members still known after the change, slot 1 first, numbered again. *)

val after_plan :
  options:Run_options.t ->
  Pokemon_engine.Plan.t ->
  Room_policy.member list ->
  Room_policy.member list
(** The members known before the plan, after all its events ran. *)

val move_changes_show : options:Run_options.t -> Pokemon_engine.Plan.t -> bool
(** Whether every change the plan may make to a member's moves also shows on the
    party menu: its events only keep, fight (a move is learnt with a new level),
    remove or swap members. An item used on a member (a TM), an evolution or a
    change not known is false. *)
