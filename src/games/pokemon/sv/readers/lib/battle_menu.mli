(** Reader: SV normal wild/trainer battle main menu (Battle, Pokémon, Bag, Run).
    Ported from PokemonSV_NormalBattleMenus.cpp, using the four stacked
    right-side button backgrounds instead of a template arrow so it works across
    all game languages with four [Box_color] probes. The selected row reads
    about (252, 211, 4), the others a solid dark navy, about (41, 63, 82). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Four [Box_color] probes over the right-hand solid background of slots 0 to 3
    (Battle, Pokémon, Bag, Run). *)

val row_id : int -> string
(** The probe id of row [slot]'s box, for a reader of the same boxes
    ({!Evolution_scene}). *)

val read : Effects.measurements -> int option
(** [Some slot] ([0] Battle, [1] Pokémon, [2] Bag, [3] Run) when exactly one row
    is bright yellow and the other three are solid dark navy (or dark and even);
    one of the three may read neither (a Pokémon's outline behind its
    translucent row) when the yellow row is steady; [None] otherwise. *)
