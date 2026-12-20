(** The presses from the save's load to the encounter, which decide how many
    advances the in-game wait comes out off by on one console: each learns its
    own in-game offset in {!Switch_rng_calibration}. GamePilot's own. *)

(** One sequence of presses, named by its action and trigger. *)
type t =
  | Wild
      (** The ["wild_rng"] action's Sweet Scent, in grass or on water
          (["wild"]). *)
  | Super_rod
      (** The ["wild_rng"] action's registered fishing rod (Good Rod or Super
          Rod), its cast and timed hook A (["super_rod"]): the fork's fishing
          target, kept apart from Sweet Scent's offset. *)
  | Gift
      (** The ["gift_rng"] action's Celadon Game Corner prize claim (["gift"]:
          the key every gift shared before each dialog learned its own). *)
  | Gift_dojo
      (** The ["gift_rng"] action's Saffron Dojo ball (["gift_dojo"]). *)
  | Gift_fossil
      (** The ["gift_rng"] action's Cinnabar Lab fossil scientist
          (["gift_fossil"]). *)
  | Gift_eevee  (** The ["gift_rng"] action's Eevee ball (["gift_eevee"]). *)
  | Gift_lapras
      (** The ["gift_rng"] action's Silph Co. Lapras employee (["gift_lapras"]).
      *)
  | Gift_starter
      (** The ["gift_rng"] action's starter ball in Oak's lab
          (["gift_starter"]). *)
  | Gift_egg
      (** The ["gift_rng"] action's Water Labyrinth egg gentleman
          (["gift_egg"]). *)
  | Static_talk
      (** The ["static_rng"] action's ["talk"] trigger: talking to the Pokémon
          from a Start menu hold (["static_talk"]). *)
  | Static_poke_flute
      (** The ["static_rng"] action's ["poke_flute"] trigger: waking a Snorlax
          with the Poké Flute (["static_poke_flute"]). *)
  | Static_walk_up
      (** The ["static_rng"] action's ["walk_up"] trigger: Ho-Oh's step onto its
          coord event (["static_walk_up"]). *)
  | Static_talk_then_a
      (** The ["static_rng"] action's ["talk_then_a"] trigger: Mewtwo's talk,
          then the timed A on its cry line (["static_talk_then_a"]). *)
  | Roamer
      (** The roaming legendary's release: Celio's lines after he is given the
          Sapphire, the timed A on the last one (["roamer"]). *)

val all : t list
(** Every sequence, in the order the calibration file lists them. *)

val wild : fishing:bool -> t
(** The ["wild_rng"] action's presses: [Super_rod] for a fishing rod (Good Rod
    or Super Rod), else [Wild] (Sweet Scent). *)

val name : t -> string
(** The sequence's key in the calibration file: ["wild"], ["super_rod"],
    ["gift"], ["gift_dojo"], ["gift_fossil"], ["gift_eevee"], ["gift_lapras"],
    ["gift_starter"], ["static_talk"], ["static_poke_flute"],
    ["static_walk_up"], ["static_talk_then_a"] or ["roamer"]. *)

val of_name : string -> t option
(** The sequence of this key; [None] for any other word. *)

val starts_from : t -> t option
(** The sequence whose learned values one that has learned none starts from: the
    prize counter's ({!Gift}) for the other gift dialogs, which differ from it
    only in their presses before the same kind of timed A; [None] for the rest,
    which start from 0. *)
