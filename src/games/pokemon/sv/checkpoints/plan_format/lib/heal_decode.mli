(** A trainer battle's healing rules as a plan writes them: ["heal"], a list of
    [{"row": R, "when": "poisoned" | "hp_yellow", "max_uses": N}] with an
    optional ["stock": S], or the older ["heal_max_uses": N]
    ({!Sv_rules.Heal_rule.of_max_uses}). *)

val heal_rules :
  where:string -> Json_field.obj -> (Sv_rules.Heal_rule.t list, string) result
(** The rules of a [trainer_battle]'s args: ["heal"], else ["heal_max_uses"],
    else none. Refused: both keys, a row or stock below 0, [max_uses] below 1,
    an unknown trigger or field. *)
