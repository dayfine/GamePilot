(** How many times one waypoint walk ({!Map_walk}) may open the map. Each map
    check costs about 7.5 s, and all but a confirm waypoint's are fallbacks for
    a minimap read that disagrees: a walk that needs many is lost, and failing
    it at once beats minutes of map screens. Ours: the fork's WorldNavigation
    never opens the map to read the player. *)

val per_walk : int
(** The map checks one walk may take (40): passing road walks took 1 to 16, a
    cave route of aim points checked at each confirm takes more. *)

type t
(** One walk's count of map checks. *)

val create : unit -> t
(** A count at 0. *)

val counted :
  t ->
  name:string ->
  (around:Stick_walk.Map_leg.point * float ->
  (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result) ->
  around:Stick_walk.Map_leg.point * float ->
  (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result
(** [counted t ~name read_on_map]: [read_on_map], counted in [t]; past
    {!per_walk} it opens no map and fails the walk [name] with
    {!Walk_reads.budget_spent_code}, a failure that repeats (no retry). *)

val summary : t -> string
(** ["map checks: 7 of 20."], for the walk's last log line. *)
