(** Verified BDSP static legendary and bonus encounter templates, base stats,
    and default trigger metadata for Ramanas Park and Sinnoh static encounters.

    Port and correction of the static encounter table in
    [https://github.com/dayfine/Arduino-Source]
    [SerialPrograms/Source/PokemonBDSP/Programs/RngManipulation/PokemonBDSP_RngTargets.{h,cpp}]
    (fixing Giratina to Lv. 70, Ramanas Park Regirock/Regice/Registeel to Lv. 70
    with forced Hidden Ability, and [advances_after_accept] to 84). Excludes
    shiny-locked gifts (Mew, Jirachi), uncatchable Origin Giratina, Shaymin
    (Flower Paradise petal noise), and roamers (Mesprit, Cresselia). *)

(** How the player reaches the encounter from the saved soft-reset position. *)
type entry_mode =
  | Ramanas_slate_chamber
      (** Saved in front of an empty Ramanas Park pedestal ([0PK] room): insert
          the slate, warp into the Mystery Space, walk up to the legendary, and
          re-identify under [1PK] before triggering. *)
  | Standing_at_encounter
      (** Saved at the target's quiet spot (or the Old Chateau TV room for
          Rotom): seeded under [0PK] before walking into the encounter scene (or
          triggering directly for Rotom). *)

(** How the final encounter input is scheduled for a static target. *)
type trigger_kind =
  | Direct_no_pokemon_model
      (** No 3D Pokemon model advances RNG during approach (e.g. Rotom TV or an
          empty Ramanas Park pedestal). *)
  | Timeline_single_confirm
      (** Enter chamber or close menu, open the cry dialog, and press confirm
          inside a blink-free gap. *)

(** Fallback or alternative entry path for a quiet-spot target. *)
type fallback_mode =
  | No_fallback
      (** Primary timeline walk-in (or direct trigger for Rotom) only. *)
  | Reidentify_1pk
      (** Walk in and re-identify under [1PK] in front of the legendary (primary
          method for Darkrai; fallback for Regigigas). *)
  | Doorway_0pk_reidentify of { npcs : int }
      (** Re-identify under [0PK] with [npcs] periodic people (including the
          player) at the room doorway before starting the timeline (Heatran:
          [npcs = 17]), with [1PK] in front as an alternative. *)

type timeline_config = private {
  npcs : int;
      (** Periodic human/player NPCs during the timeline (1 = player only). *)
  pokemon_models : int;
      (** Aperiodic 3D Pokemon models in the encounter scene (0 or 1). *)
  white_delay_seconds : float;
      (** Cutscene or room-load pause in seconds before actors initialize. *)
  advance_delay : int;
      (** Fixed advances consumed before timeline simulation starts. *)
  opening_advances : int;
      (** Advances consumed at the timeline trigger press (2 for quiet-spot
          walk-ins: 1 trigger draw + 1 on menu close; 0 otherwise). *)
  timeline_buffer : int option;
      (** Advances before target to start the timeline countdown and walk-in, or
          [None] when no timeline walk-in is used. *)
}
(** Per-target timeline parameters from the sourced target table. *)

type t = {
  id : string;  (** Lowercase slug (e.g. ["kyogre"], ["groudon"]). *)
  template : Static_encounter.template;  (** RNG generation template. *)
  base_stats : Static_encounter.base_stats;
      (** Species base stats for summary stat calibration. *)
  entry_mode : entry_mode;
      (** Whether the encounter requires a Ramanas Park slate-chamber warp or
          starts from a quiet-spot save. *)
  default_trigger : trigger_kind;  (** Default trigger archetype. *)
  advances_after_accept : int;
      (** Starting blind delay after the final confirm input, counted from the
          advance at the confirm on a timeline restarted at the cry-dialog open
          (the [reset] trigger model). *)
  advances_after_chamber_confirm : int;
      (** Advances from the confirm press to the encounter's generation, counted
          from the advance at the confirm on the chamber timeline that keeps
          running from the [1PK] anchor through the cry dialog (the [continuous]
          trigger model). 85 by default, fitted on Latios/Latias attempts; 87
          for Groudon, the one value that fits its attempts logged with a
          Pokemon blink phase. Both are fitted with [advance_offset] 0; other
          targets take the default. *)
  save_spot : string;
      (** Where to save and seed under [0PK] before starting an attempt. *)
  timeline : timeline_config;  (** Per-target timeline parameters. *)
  fallback : fallback_mode;
      (** Fallback or doorway re-identification mode for quiet-spot targets. *)
}
(** One verified static encounter target. *)

val all : t list
(** Every supported Ramanas Park and Sinnoh static encounter. *)

val find : string -> t option
(** Looks up a target by its lowercase {!t.id} slug (e.g. ["kyogre"],
    ["groudon"]). *)
