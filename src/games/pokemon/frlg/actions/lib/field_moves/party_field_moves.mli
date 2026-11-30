(** The party's field move users as the run knows them now, and as the game's
    last save holds them. Ported from the fork's AutoStory: the users kept with
    its party cache (Programs/AutoStory/PokemonFRLG_AutoStoryPartyRoster.h,
    [PartyCache::users()], [invalidate()]), the save's copy
    ([StoryEnv::saved_field_moves], written at each save in
    PokemonFRLG_AutoStoryEvents.cpp, restored after a load in
    PokemonFRLG_AutoStory.cpp) and [keep_field_move_users()]
    (PokemonFRLG_AutoStory.cpp), which reads the kept text at the start and
    writes it at each save.

    Where we differ: the text is kept per console in {!Field_move_users_file}
    instead of AutoStory's settings, and with no console (mGBA) it is kept for
    the run only. *)

type t
(** The users now and the save's copy. *)

val create : ?saved:Saved_field_move_users.t -> unit -> t
(** The users now are the save's (default: nobody, kept nowhere). *)

val for_console :
  ?path:string -> log:(string -> unit) -> console_id:string option -> unit -> t
(** The users [console_id]'s save holds, read from {!Field_move_users_file}, and
    written back there at each save that changes them (a line logs the new
    text); an entry that can not be read is logged and dropped (its move is
    found by a party scan), as is a file that can not be read. With no console,
    {!create}. [path]: the file (default {!Field_move_users_file.default_path}).
*)

val users : t -> Field_move_users.t
(** Who uses each field move now. *)

val record : t -> move:string -> slot:int -> species:string -> unit
(** [move]'s user found in [slot]. *)

val forget : t -> string -> unit
(** No member uses [move]. *)

val invalidate : log:(string -> unit) -> why:string -> t -> unit
(** The party's order changed ([why]: a deposit, a withdrawal): nobody is known.
    The save's copy is kept: a load restores it. *)

val saved : t -> unit
(** The game saved: the save holds the users now (and they are kept). *)

val back_to_save : t -> unit
(** The game went back to its save (a reload, a reset, a failed run): the users
    are the save's again. *)
