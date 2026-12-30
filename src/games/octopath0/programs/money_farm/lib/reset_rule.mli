(** When a battle of the money farm is given up and the game reset, so that it
    starts again from the last save. GamePilot's own. *)

(** Why the game is reset. *)
type reason =
  | Collector_down  (** the member who takes the money fell before moving *)
  | No_money  (** the skill that takes the money failed *)
  | Too_many_down of int  (** this many members have fallen *)
  | Lost of string
      (** a walk or the battle went another way, such as a wild battle on the
          walk: what did not show *)

(** What the member who takes the money has done so far. *)
type collecting =
  | Not_moved of { down : bool }  (** before that member's move *)
  | Paid  (** the skill took the money *)
  | Failed  (** the skill took nothing *)

val most_down : int
(** The most fallen members, front and back together, that a battle goes on
    with. *)

val reason : collecting -> down:int -> reason option
(** Why to reset now, with [down] members fallen; [None] goes on. *)

val text : reason -> string
(** The reason, for the log. *)
