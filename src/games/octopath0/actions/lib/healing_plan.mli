(** What to do next so the whole party stands, is nearly full and is in its
    place, from the cards on the ship's menu. Pure. *)

type party =
  (Octopath0_readers.Party_member.place * Octopath0_readers.Party_cards.card)
  list
(** The eight cards by place. *)

(** The next thing to do in the menu. *)
type step =
  | Revive  (** [Reviver] revives one fallen member. *)
  | Heal_front  (** [Healer] heals the whole front once. *)
  | Swap of
      Octopath0_readers.Party_member.place
      * Octopath0_readers.Party_member.place
      (** These two change places: a hurt back member comes to the front, or a
          member goes home. *)
  | Ready  (** Nothing: everyone is healed and at home. *)

val next : party -> (step, string) result
(** Revives first, then brings hurt back members forward in exchange for front
    members who are not hurt (never the [Healer]), heals the front, and last
    puts everyone back. An error says which healer is down or lacks the SP. *)

val check_ready : party -> (unit, string) result
(** Whether a battle may start: everyone at home and the [Healer] with the SP
    for BP傳遞 in the battle and one heal after it. *)

val fallen : party -> int
(** How many members are down. *)

val sp : party -> int
(** Everyone's SP together. *)
