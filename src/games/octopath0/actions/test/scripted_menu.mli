(** The ship's menu, played: its pages and hands answer the presses, the
    healers' skills change HP and SP, and members change places. *)

(** What was done in the menu. *)
type action =
  | Casts of Octopath0_readers.Party_member.t  (** This healer's skill. *)
  | Uses of
      Octopath0_readers.Healing_item.t * Octopath0_readers.Party_member.place
      (** An item from the bag, on the member there. *)
  | Swaps of
      Octopath0_readers.Party_member.place
      * Octopath0_readers.Party_member.place
      (** The members of the two places. *)
  | Presses_plus  (** +, which would remove a member. *)
[@@deriving show]

type game
(** The ship with its party. *)

val start :
  ?hp:(Octopath0_readers.Party_member.t * int) list ->
  ?sp:(Octopath0_readers.Party_member.t * int) list ->
  ?at:
    (Octopath0_readers.Party_member.t * Octopath0_readers.Party_member.place)
    list ->
  ?swaps_work:bool ->
  ?bag:(Octopath0_readers.Healing_item.t * int) list ->
  unit ->
  game
(** A party at home with full HP and SP, but for the given ones, and a bag with
    the farm's items on their rows. *)

val steps : game -> Octopath0_actions.Ship_healing.game_steps
(** The steps over it. *)

val actions : game -> action list
(** What was done so far, in order. *)

val closed : game -> bool
(** The menu is closed. *)
