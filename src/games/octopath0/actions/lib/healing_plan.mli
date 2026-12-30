(** What to do next so the whole party stands, is nearly full and is in its
    place, from the cards on the ship's menu. Pure. *)

type party =
  (Octopath0_readers.Party_place.t * Octopath0_readers.Party_cards.card) list
(** The eight cards by place. *)

(** The next thing to do in the menu. *)
type step =
  | Revive  (** The setup's [reviver] revives one fallen member. *)
  | Heal_front  (** The setup's [healer] heals the whole front once. *)
  | Use_item of
      Octopath0_readers.Healing_item.t * Octopath0_readers.Party_place.t
      (** An item from the bag: a plum for a healer short of SP, or an olive for
          the fallen [reviver], whom nobody else can revive. *)
  | Swap of Octopath0_readers.Party_place.t * Octopath0_readers.Party_place.t
      (** These two change places: a hurt back member comes to the front, or a
          member goes home. *)
  | Ready  (** Nothing: everyone is healed and at home. *)

val next : setup:Party_setup.t -> party -> (step, string) result
(** Revives first, then brings hurt back members forward in exchange for front
    members who are not hurt (never the [healer]), heals the front, and last
    puts everyone back, with the [healer] fit for the next battle. A healer
    short of SP is given a plum first. An error says who is not in the party. *)

val check_ready : setup:Party_setup.t -> party -> (unit, string) result
(** Whether a battle may start: everyone at home and the [healer] with the SP
    for BP傳遞 in the battle and one heal after it. *)

val fallen : party -> int
(** How many members are down. *)

val sp : party -> int
(** Everyone's SP together. *)
