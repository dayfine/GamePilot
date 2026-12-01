(** A plan's declared preconditions: facts of the save its goal implies that no
    event's args say, from [metadata.preconditions] (Programs-As-Goals, section
    2). The pre-flight checks them with the needs {!Plan_needs} derives, and
    refuses the run before its first event when one fails. GamePilot's own.

    {v
"preconditions": {"badges": 8, "hall_of_fame": true}
"preconditions": {"badges": ["boulder", "cascade", "thunder"]}
"preconditions": {"caught": 60}
"preconditions": {"free_party_slots": 1}
    v}

    [badges] is a count (at least that many, 0 to 8) or the badges by name
    ({!Frlg_readers.Trainer_card_front.badge_names}); [hall_of_fame] takes
    [true] (the Hall of Fame entered); [caught] a count, at least that many
    species caught (0 to 386: Oak's National Dex asks for 60), read off the
    Trainer Card (pokefirered src/trainer_card.c); [free_party_slots] a count (1
    to 6) of empty party slots, read off the party (room for a catch that must
    not stop on a full party, as a static encounter's). *)

val needs : Pokemon_engine.Plan.t -> (Need.t list, string) result
(** The plan's declared preconditions as needs: [[]] when it declares none.
    [Error] naming the field for a field not known, a count out of range, a
    badge not known, or a value of the wrong type. *)
