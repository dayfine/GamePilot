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
      (** Saved directly in front of the encounter (e.g. Spear Pillar, Lake
          caverns, Turnback Cave, Stark Mountain, Newmoon Island, Hall of
          Origin, Old Chateau): recover the seed in place and proceed straight
          to the encounter trigger without inserting a slate or warping. *)

(** How the final encounter input is scheduled for a static target. *)
type trigger_kind =
  | Direct_no_pokemon_model
      (** No 3D Pokemon model advances RNG during approach (e.g. Rotom TV or an
          empty Ramanas Park pedestal). *)
  | Timeline_single_confirm
      (** Enter chamber or close menu, open the cry dialog, and press confirm
          inside a blink-free gap. *)

type t = {
  id : string;  (** Lowercase slug (e.g. ["kyogre"], ["groudon"]). *)
  template : Static_encounter.template;  (** RNG generation template. *)
  base_stats : Static_encounter.base_stats;
      (** Species base stats for summary stat calibration. *)
  entry_mode : entry_mode;
      (** Whether the encounter requires a Ramanas Park slate-chamber warp or is
          triggered directly from the saved standing position. *)
  default_trigger : trigger_kind;  (** Default trigger archetype. *)
  advances_after_accept : int;
      (** Starting blind delay after the final confirm input, counted from the
          advance at the confirm on a timeline restarted at the cry-dialog open
          (the [reset] trigger model). *)
  advances_after_chamber_confirm : int;
      (** Advances from the confirm press to the encounter's generation, counted
          from the advance at the confirm on the chamber timeline that keeps
          running from the [1PK] anchor through the cry dialog (the [continuous]
          trigger model). 85 by default, from eight Latios/Latias console
          attempts (2026-11-29); 87 for Groudon, the one value that fits both of
          its two attempts logged with a Pokemon blink phase (2026-11-27). Both
          are fitted with [advance_offset] 0. Other targets keep the default
          until a console run measures them. *)
}
(** One verified static encounter target. *)

val all : t list
(** Every supported Ramanas Park and Sinnoh static encounter. *)

val find : string -> t option
(** Looks up a target by its lowercase {!t.id} slug (e.g. ["kyogre"],
    ["groudon"]). *)
