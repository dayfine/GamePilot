(** A walk's ["stay_centred": {"max_ratio": r}]
    ({!Sv_rules.Walk_args.stay_centred}): [r] a number above 0, on ["legs"]
    alone and not with ["end": "area_change"], whose holds race the fade on
    their own. *)

val stay_centred :
  where:string ->
  Json_field.obj ->
  path:Sv_rules.Walk_args.path ->
  until:Sv_rules.Walk_args.until option ->
  (Sv_rules.Walk_args.stay_centred option, string) result
(** [None] when the walk gives no ["stay_centred"]; [where] prefixes its errors
    (["...args."]). *)
