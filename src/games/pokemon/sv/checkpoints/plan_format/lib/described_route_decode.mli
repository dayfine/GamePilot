(** The ["described"] of a route's file ({!Sv_rules.Described_route}): its
    [legs], and the [landmarks] and [sights] they name
    ([docs/design/sv/SV-Route-Legs.md]). *)

val described :
  where:string -> Json_field.obj -> (Sv_rules.Described_route.t, string) result
(** Read and checked ({!Sv_rules.Described_route.check}). An unknown field or
    word, a missing required field, an ["until"] with no end or two, no legs or
    headings and a heading outside -180..180 are an [Error] too; it names the
    field. *)
