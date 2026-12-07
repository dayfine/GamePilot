(** Reader: SV normal wild/trainer battle main menu (Battle, Pokémon, Bag, Run).
    Ported from PokemonSV_NormalBattleMenus.cpp, using the four stacked
    right-side button backgrounds instead of a template arrow so it works across
    all game languages with four [Box_color] probes.

    Measured on console A (Violet, 2026-12-01, wild Tarountula):
    - Selected row (x=1760..1860): RGB (252, 211, 4) — bright SV yellow.
    - Unselected rows (x=1760..1860): RGB (41, 63, 82), stddev sum <= 6 — solid
      SV dark navy. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Four [Box_color] probes over the right-hand solid background of slots 0 to 3
    (Battle, Pokémon, Bag, Run). *)

val row_id : int -> string
(** The probe id of row [slot]'s box, for a reader of the same boxes
    ({!Evolution_scene}). *)

val read : Effects.measurements -> int option
(** [Some slot] ([0] Battle, [1] Pokémon, [2] Bag, [3] Run) when exactly one row
    is bright yellow and the other three are solid dark navy; [None] otherwise.
*)
