(** The file of a walk that its legs steer ({!Sv_rules.Route_legs}): [legs], a
    list, and [landmarks], an object of each one's [looks] and [read_by] by its
    name. [docs/design/sv/SV-Route-Legs.md] has the fields and an example. *)

val route :
  where:string -> Yojson.Safe.t -> (Sv_rules.Route_legs.t, string) result
(** [where] is the file, before each error's field. An unknown field or word, a
    missing required field, a leg with both ["to"] and ["pass"], an ["until"]
    with no end or two, a ["beside"] of no side, a blank ["read_by"] and what
    {!Sv_rules.Route_legs.make} refuses are an [Error]. *)
