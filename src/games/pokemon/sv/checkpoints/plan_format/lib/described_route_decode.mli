(** A section's described route ({!Sv_rules.Described_route}) from its two
    files: [route.json], the legs, and [landmarks.json], what they look for
    ([docs/design/sv/SV-Route-Legs.md]). *)

val section :
  route:Yojson.Safe.t ->
  landmarks:Yojson.Safe.t ->
  ( Sv_rules.Described_route.route * Sv_rules.Described_route.landmarks,
    string )
  result
(** Both files read and checked against each other
    ({!Sv_rules.Described_route.check}). An unknown or missing field, no legs or
    headings, a heading outside -180..180, a share outside 0..1 and a surface
    other than grass are an [Error] too; it names the file and the field. *)
