(** A plan's [mash_until_prompt] and [answer_prompts] on the Switch: A through a
    talk until a choice box shows ({!Sv_walk.Mash_until_prompt}), and a run of
    such boxes answered as the fork's League interview answers them (checkpoint
    87, PokemonSV_AutoStory_Segment_33.cpp). *)

val mash_until_prompt :
  name:string ->
  settle_ms:int ->
  limit_ms:int ->
  Sv_walk.Walk_and_talk.game_steps ->
  (unit, Engine_run.Failure.cause) result
(** A on each finished line until a box stays [settle_ms] without its arrow;
    fails after [limit_ms]. *)

val answer_steps :
  answers:int list -> settle_ms:int -> limit_ms:int -> Sv_rules.Action.t list
(** What an [answer_prompts] plays, as plan events: per answer a
    [Mash_until_prompt], a [Press_button] Down (positive) or Up (negative)
    [|answer|] times, none at 0, then a [Mash_button] A for 1000 ms. *)

val answer_prompts :
  name:string ->
  answers:int list ->
  settle_ms:int ->
  limit_ms:int ->
  Sv_walk.Walk_and_talk.game_steps ->
  (unit, Engine_run.Failure.cause) result
(** {!answer_steps} played in order; the first that fails stops the rest. *)
