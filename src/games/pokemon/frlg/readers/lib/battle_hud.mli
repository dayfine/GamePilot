(** Reader: the wild battle HUD's foe and player HP bars and the foe's major
    status badge. GamePilot's own (not in the fork); the badge is read by its
    colour ([pokefirered] [src/battle_interface.c], [sStatusIconColors]), so it
    does not depend on the game's language.

    The readers are gated by {!Battle_screen.foe_box} or
    {!Battle_screen.player_box}: subscribe {!Battle_screen.probes} too. *)

(** Observed major status condition on the wild foe's HP box. *)
type foe_status =
  | Healthy  (** Cream HP box background with no status badge. *)
  | Asleep  (** Silver/grey [SLP] badge. *)
  | Paralyzed  (** Yellow [PAR] badge. *)
  | Other_status  (** Purple [PSN], orange-red [BRN], or cyan [FRZ] badge. *)

val probes : Wire.probe_spec list
(** The 25 HUD probes (12 foe HP segments, 12 player HP segments, and 1 foe
    status badge) in GBA picture coordinates. *)

val foe_hp_ratio : Effects.measurements -> float option
(** Estimated wild foe HP fraction in [0.0 .. 1.0] across the 48-pixel GBA foe
    HP bar, or [None] when {!Battle_screen.foe_box} is absent or no foe HP
    segment probes are present in the frame. *)

val player_hp_ratio : Effects.measurements -> float option
(** Estimated active player HP fraction in [0.0 .. 1.0] across the 48-pixel GBA
    player HP bar, or [None] when {!Battle_screen.player_box} is absent or no
    player HP segment probes are present in the frame. *)

val foe_status : Effects.measurements -> foe_status option
(** Classified major status on the wild foe's HP box, or [None] when
    {!Battle_screen.foe_box} is absent or the status probe is missing from the
    frame. *)

type par_margins = {
  chroma : float;  (** Brightest channel minus dimmest, 0 to 255. *)
  blue_share : float;  (** Blue's share of the channel sum. *)
  red_green_gap : float;
      (** Red and green's difference as a share of the channel sum. *)
}
(** How the foe status probe reads against the yellow PAR badge. *)

val par_margins : Effects.measurements -> par_margins option
(** The status probe's {!par_margins}, gated like {!foe_status}. *)

val par_min_chroma : float
(** 60: the least chroma {!Paralyzed} reads. *)

val par_max_blue_share : float
(** 0.27: the most blue share {!Paralyzed} reads. *)

val par_max_red_green_gap : float
(** 0.04: the most red-green gap {!Paralyzed} reads. *)

val foe_asleep : Effects.measurements -> bool option
(** [Some true] when {!foe_status} is [Some Asleep], [Some false] for any other
    status reading, or [None] when {!foe_status} is [None]. *)

val player_status : Effects.measurements -> foe_status option
(** Classified major status on the active player's HP box, or [None] when
    {!Battle_screen.player_box} is absent or the probe is missing. *)

val player_par_margins : Effects.measurements -> par_margins option
(** {!par_margins} of our status probe (the badge under the HP label), gated
    like {!player_status}. *)
