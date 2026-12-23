(** The party changes of a FireRed plan that no PC box sees, read from its
    events, so a box census can follow them with the box changes
    ({!Box_deposits}). GamePilot's own. *)

(** A party change no box sees. *)
type t =
  | Leaves of string list
      (** [daycare_leave]: the first party member of each species, in order. *)
  | Takes of string
      (** [daycare_take]: this species back, at the end of the party. *)
  | Swaps of int * int  (** [party_swap] of two slots (from 1). *)
  | Swaps_to of string * int
      (** [party_swap]: the first member of the species with the slot's. *)

val moves_party : options:Run_options.t -> Pokemon_engine.Plan.event -> bool
(** Whether the event, or one in its branches, makes such a move: a Day Care
    action, or a [party_swap] of two slots or of a species to a slot. *)

val of_event :
  options:Run_options.t -> Pokemon_engine.Plan.event -> (t list, string) result
(** The event's moves, or why they are not known: one in a branch or one that
    may be skipped. *)

val swaps_slots : t -> bool
(** Whether it names a party slot by its number. *)
