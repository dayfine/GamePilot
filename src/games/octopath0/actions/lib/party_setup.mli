(** How a program's party stands on the ship, and who heals it there. *)

type t = {
  homes :
    (Octopath0_readers.Character.t * Octopath0_readers.Party_place.t) list;
      (** Each member's place in a battle. *)
  healer : Octopath0_readers.Character.t;
      (** Whose first skill on the recovery page heals the whole front. *)
  reviver : Octopath0_readers.Character.t;
      (** Whose first skill on the recovery page revives a fallen member. *)
}
(** A party's setup. *)

val home :
  t -> Octopath0_readers.Character.t -> Octopath0_readers.Party_place.t option
(** The member's place in a battle; [None] for one the setup does not name. *)
