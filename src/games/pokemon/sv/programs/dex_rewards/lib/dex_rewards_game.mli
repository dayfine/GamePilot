(** SV Pokédex rewards and Exp. Candies: one checkpoint from the overworld on
    foot, back to it. {!claim_action} claims every Pokédex book's rewards
    ({!Claim_dex_rewards}); {!candies_action} uses every Exp. Candy in the Bag
    on one party member ({!Use_exp_candies}). The end save is the runner's
    ([save_end]), made with the save AutoStory's checkpoints end with
    ({!Sv_actions.Live_tutorial_save}); a test pass with [--no-save-after-pass]
    leaves it out. *)

type config = {
  game : Sv_actions.Game_choice.t;  (** for the log: the game on the console *)
  slot : int;  (** the party slot the candies go to, 1 to 6 *)
}
(** A run's options. *)

val claim_action : string
(** ["claim_dex_rewards"]. *)

val candies_action : string
(** ["use_exp_candies"]. *)

val config_of_options : Run_options.t -> (config, string) result
(** The run's [game] and [slot]. *)

val check_plan : Sv_engine.Plan.t -> (unit, string) result
(** Reject a plan with no event, or one naming anything but the two actions with
    no args. *)

val make :
  log:(string -> unit) -> picture:Wire.box -> config -> Sv_engine.Game.t
(** The game for {!Sv_engine.Runner.run}. *)
