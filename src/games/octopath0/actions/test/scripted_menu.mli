(** The ship's menu, played: its pages and hands answer the presses, the
    healers' skills change HP and SP, and members change places. *)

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

val actions : game -> string
(** The skills cast, the items used, the swaps and any + pressed, in order. *)

val closed : game -> bool
(** The menu is closed. *)
