(** Checking a batch after it was carried out, against a fresh reading of its
    boxes: each spare's source slot must be empty and its target slot must hold
    that very copy (species, form and games). *)

type failure = {
  place : Home_box.place;
  expected : Home_box.observation;
  observed : Home_box.observation;
}
(** A slot that does not read as the batch leaves it. *)

val batch : Batch_route.t -> int -> (Batch_route.batch, string) result
(** Batch [n] of the route, from 1; an error when there is no such batch. *)

val boxes : Batch_route.batch -> int list
(** The boxes the check reads: every source and target box of the batch. *)

val check : Batch_route.batch -> Home_box.observed -> failure list
(** The batch's slots that do not read as expected, sources and targets in
    staging order; none when the batch went through. *)
