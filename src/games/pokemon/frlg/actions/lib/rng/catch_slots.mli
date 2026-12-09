(** A wild or static RNG plan's catch roles over the default Phase 1 and Phase 2
    slots ({!Battle_catch_steps.default_phase1_slots}): ["status_move"] (1-4),
    the status user's move, e.g. Stun Spore, whose paralysis does not wear off,
    against a foe that knocks the sleeper out on a second switch-in; and, for
    Phase 1, ["wall_slot"] (1-6), a tank sent in first after a faint. *)

val phase1 :
  where:string ->
  Json_field.obj ->
  (Battle_catch_steps.phase1_slots, string) result
(** The Phase 1 slots with the plan's ["status_move"] and ["wall_slot"]. *)

val phase2 :
  where:string ->
  Json_field.obj ->
  (Battle_catch_steps.phase2_slots, string) result
(** The Phase 2 slots with the plan's ["status_move"]. *)
