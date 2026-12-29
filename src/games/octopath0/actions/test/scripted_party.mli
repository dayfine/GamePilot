(** A party for the scripted menu, with made-up members. *)

val healer : Octopath0_readers.Character.t
(** Front of row 1; heals the front. *)

val reviver : Octopath0_readers.Character.t
(** Back of row 1; revives. *)

val fighter : int -> Octopath0_readers.Character.t
(** Front of row 2, 3 or 4, by its number. *)

val reserve : int -> Octopath0_readers.Character.t
(** Back of row 2, 3 or 4, by its number. *)

val setup : Octopath0_actions.Party_setup.t
(** All eight at home. *)
