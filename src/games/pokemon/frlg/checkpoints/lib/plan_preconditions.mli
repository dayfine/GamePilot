(** A plan's declared preconditions ([metadata.preconditions]): facts of the
    save its goal implies that no event's args say, checked by the pre-flight
    with the needs {!Plan_needs} derives. GamePilot's own.

    {v
"preconditions": {"badges": ["boulder", "cascade"], "caught": 60}
"preconditions": {"badges": 8, "hall_of_fame": true, "free_party_slots": 1}
"preconditions": {"any_item": ["super-repel", "max-repel"]}
    v} *)

val needs : Pokemon_engine.Plan.t -> (Need.t list, string) result
(** The plan's declared preconditions as needs: [[]] when it declares none.
    [Error] naming the field for a field not known, a count out of range, a
    badge not known, or a value of the wrong type. *)
