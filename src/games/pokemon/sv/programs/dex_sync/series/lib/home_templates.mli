(** Reads Pokémon HOME's shared templates and Scarlet/Violet's HOME game icon
    from the repository before a run starts. *)

val load :
  Sv_actions.Game_choice.t -> (Pokemon_home.Home_bank.templates, string) result
(** Load the PNG templates needed by {!Pokemon_home.Box_sync.run} for Scarlet or
    Violet. *)
