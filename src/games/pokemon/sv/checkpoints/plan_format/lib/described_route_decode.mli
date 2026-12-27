(** The ["described"] of a route's file ({!Sv_rules.Described_route}): its
    [legs], and the [landmarks] and [sights] they look for
    ([docs/design/sv/SV-Route-Legs.md]). *)

val described :
  where:string -> Json_field.obj -> (Sv_rules.Described_route.t, string) result
(** Read and checked ({!Sv_rules.Described_route.check}). An unknown field, a
    missing one other than [note] and [read_by], no legs or headings, a heading
    outside -180..180, a share outside 0..1 and a surface other than grass are
    an [Error] too; it names the field. *)
