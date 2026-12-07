(** Reader: the Trainer Card's front (Start menu, the player's name), its eight
    badge slots and its stars, laid out as pret pokefirered's
    [src/trainer_card.c] ([DrawStarsAndBadgesOnCard]) draws them. New, as the
    fork reads no badges. The first star is the Hall of Fame
    ([GAME_STAT_ENTERED_HOF]). Thresholds come from renders of pret's graphics
    and allow a capture 10% off in colour, so a card 90% faded in reads as the
    card. *)

val probes : Wire.probe_spec list
(** Every probe {!front_shown} and {!read} need. *)

val badge_names : string list
(** The eight badges in slot order, as plans name them: ["boulder"],
    ["cascade"], ["thunder"], ["rainbow"], ["soul"], ["marsh"], ["volcano"],
    ["earth"]. *)

type t = {
  badges : bool list;  (** Each slot earned, in {!badge_names}' order. *)
  stars : int;  (** 0 to 4. *)
}
(** What the card's front shows: the badges earned and the stars. *)

val earned : t -> string list
(** The earned badges' names. *)

val hall_of_fame : t -> bool
(** At least one star: the Hall of Fame entered. *)

val to_string : t -> string
(** ["3 badges (boulder, cascade, thunder), no star"]. *)

(** {1 Thresholds} *)

val min_body_channel : float
(** The card's body above the money row, striped white and the card's palest
    tint: each channel's mean from this (the card 212.5 at least 10% darker, the
    nearest other frame 153)... *)

val max_body_stddev_sum : float
(** ...and the channels' stddev summed at most this (36.5 on the bronze card).
*)

val min_strip_sum : float
(** The BADGES strip left of the first slot (x 12 to 27, y 130 to 141), in the
    card's color: channel sum from this (527 on the gold card)... *)

val max_strip_sum : float
(** ...to this (643 on the silver card; 689 and 700 on two mGBA frames of white
    menus over the overworld). *)

val min_body_over_strip : float
(** The body's channel sum above the strip's by at least this (106 on the silver
    card, the closest; 45 on the nearest frame that is not the card). *)

val max_strip_stddev_sum : float
(** Its stddev summed at most this (46.7 on the gold card). *)

val dark_max : int
(** A badge's outline: each channel at most this. No empty slot has such a pixel
    on any card color. *)

val min_badge_share : float
(** An earned slot: dark pixels in its middle 12 by 12 at least this share (the
    Boulder Badge has 0.11, the fewest). *)

val min_star_share : float
(** A star: its tile's pixels in the star's yellow ((255, 214, 82) on mGBA) at
    least this share (23 of 64 pixels when drawn). *)

(** {1 Reader} *)

val front_shown : Effects.measurements -> bool
(** The card's front, faded in: its body white and its BADGES strip in the
    card's color. *)

val read : Effects.measurements -> t option
(** The badges and stars; [None] unless {!front_shown}. *)
