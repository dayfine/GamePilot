(** {!Claim_dex_rewards} and {!Use_exp_candies} on the live effect handler: each
    holds its readers' probes while it runs and reads fresh frames. *)

val claim :
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (Claim_dex_rewards.book_claim list, Engine_run.Failure.cause) result
(** {!Claim_dex_rewards.run}, each reward message's frame kept in the run
    folder. *)

val use_candies :
  picture:Wire.box ->
  log:(string -> unit) ->
  slot:int ->
  unit ->
  (Pokemon_battle.Level_up.outcome list, Engine_run.Failure.cause) result
(** {!Use_exp_candies.run} on party slot [slot]. *)
