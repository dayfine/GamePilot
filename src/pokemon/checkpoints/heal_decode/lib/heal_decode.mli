(** A battle's healing rules ({!Heal_policy.Heal_rule}) as a plan writes them:
    ["heal"], a list of
    [{"row": R | "use": "hp" | "poison_cure", "when": "poisoned" | "hp_yellow" |
     "hp_below", "max_uses": N}], an optional ["stock": S] (with a row) and
    ["hp_below": P]; or the older ["heal_max_uses": N]
    ({!Heal_policy.Heal_rule.of_max_uses}). Its own library, apart from
    {!Pokemon_plan_format}, so a game family without the navigation grid (SV)
    decodes the rules without linking the grid's plan format. *)

val heal_rules :
  where:string ->
  Json_field.obj ->
  (Heal_policy.Heal_rule.t list, string) result
(** The rules of a battle's args: ["heal"], else ["heal_max_uses"], else none.
    Refused: both keys, both or neither of row and use, an unknown use, a stock
    with use, a row or stock below 0, [max_uses] below 1, an [hp_below] outside
    1 to 100 or missing for [hp_below], an unknown trigger or field. *)
