(** The party the farm plays with: what each member does, who that is and where
    they stand. Another party with the same skills needs only another {!t}. *)

(** What a member does for the farm. *)
type role =
  | Healer  (** Heals the front on the ship; passes BP in the battle. *)
  | Reviver  (** Revives on the ship. *)
  | Netter  (** Slows the octopus with 黏著捕網. *)
  | Netter_reserve  (** Behind [Netter]. *)
  | Decoy  (** Draws the attacks with 挑釁. *)
  | Thief  (** Escapes for the party; behind [Decoy]. *)
  | Collector  (** Takes the money with 收錢. *)
  | Collector_reserve  (** Behind [Collector]. *)

type member = {
  who : Octopath0_readers.Character.t;
  home : Octopath0_readers.Party_place.t;  (** Their place in a battle. *)
}
(** Who has a role. *)

type t = role -> member
(** A party. *)

val recorded : t
(** The party of the recorded rounds. *)

val role_of : t -> Octopath0_readers.Character.t -> role option
(** The character's role; [None] for one not in the party. *)

val members : t -> Octopath0_readers.Character.t list
(** Everyone in it: whom the readers look for. *)

val setup : t -> Octopath0_actions.Party_setup.t
(** Where they stand and who heals. *)
