(** A wild or static RNG plan's catch roles over the default Phase 1 and Phase 2
    slots ({!Catch_policies.default_phase1_slots}): ["status_move"] (1-4), the
    status user's move, e.g. Stun Spore, whose paralysis does not wear off,
    against a foe that knocks the sleeper out on a second switch-in; and, for
    Phase 1, ["wall_slot"] (1-6), a tank sent in first after a faint, and
    ["chipper"], the wall's chip moves in place of False Swipe
    ({!Catch_chip_plan}). *)

val phase1 :
  where:string -> Json_field.obj -> (Catch_policies.phase1_slots, string) result
(** The Phase 1 slots with the plan's ["status_move"] and ["wall_slot"]. *)

val phase2 :
  where:string -> Json_field.obj -> (Catch_policies.phase2_slots, string) result
(** The Phase 2 slots with the plan's ["status_move"]. *)

val chipper :
  where:string ->
  Json_field.obj ->
  (Catch_chip_plan.chipper option, string) result
(** The plan's optional ["chipper"]: [{"species", "level", "moves"} ] (slugs in
    move-slot order), optional ["attack"] and ["sp_attack"] off its summary,
    ["ko_risk"] and ["ko_budget"] (0 to 1, {!Catch_chip_plan.default_ko_risk});
    it is the ["wall_slot"] member, which it requires. *)
