(** Reader: each party member's HP bar fraction and major status badge on the
    single-layout party screen. GamePilot's own (not in the fork); coordinates
    follow pokefirered's single party box layout, and status is read by colour
    so it does not depend on the game's language.

    Gated by {!Party_menu.party_menu} and {!Party_menu.slot_empty}: subscribe
    {!Party_menu.probes} too. *)

(** Whether a party slot shows a major status badge instead of its level. *)
type status =
  | Healthy  (** Blue/cyan party plate with the white level text. *)
  | Statused  (** Major status badge (PSN, PAR, BRN, SLP, FNT) over the slot. *)

type status_margins = {
  red_share : float;  (** Red's share of the channel sum. *)
  blue_share : float;  (** Blue's share of the channel sum. *)
}
(** How a slot's status box reads against the healthy plate thresholds. *)

type member_health = {
  slot : int;  (** 1-based party slot (1..6). *)
  hp_ratio : float option;
      (** Remaining HP fraction in [0.0 .. 1.0], or [None] when unread. *)
  status : status option;  (** Observed status, or [None] when unread. *)
}
(** HP and status read for one occupied party slot. *)

val probes : Wire.probe_spec list
(** The 78 party health probes (12 HP segments and 1 status box per slot) in GBA
    picture coordinates. *)

val healthy_max_red_share : float
(** 0.322: the highest red share {!Healthy} accepts. *)

val healthy_min_blue_share : float
(** 0.337: the lowest blue share {!Healthy} accepts. *)

val hp_ratio : Effects.measurements -> int -> float option
(** Estimated HP fraction in [0.0 .. 1.0] for 1-based [slot], or [None] when not
    on the party screen, the slot is empty, or its probes are missing. *)

val status : Effects.measurements -> int -> status option
(** Observed {!status} for 1-based [slot], gated like {!hp_ratio}. *)

val status_margins : Effects.measurements -> int -> status_margins option
(** {!status_margins} for 1-based [slot], gated like {!hp_ratio}. *)

val read_all : Effects.measurements -> member_health list
(** {!member_health} for slots [1 .. Party_menu.members m], or [[]] when not on
    the party screen. *)
