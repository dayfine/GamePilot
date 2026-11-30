(** The field move users as the last save holds them, and where they are kept
    beyond the run, called at each save. Ported from the fork's
    Programs/AutoStory/PokemonFRLG_AutoStoryFieldMoveUsers.h and .cpp, which
    keep the users a save holds beside those known now. Where we differ: the
    fork keeps them in AutoStory's settings; GamePilot keeps them on disk, per
    console ({!Field_move_users_file}), through [keep]. *)

type t
(** The users in the save, and how they are kept. *)

val create : ?keep:(Field_move_users.t -> unit) -> Field_move_users.t -> t
(** The save holds these users; [keep] (none by default) keeps the users of each
    later save. *)

val save : t -> Field_move_users.t -> unit
(** A save holds [users]: kept here, and by [keep] if there is one. *)

val users : t -> Field_move_users.t
(** The users the last save holds. *)
