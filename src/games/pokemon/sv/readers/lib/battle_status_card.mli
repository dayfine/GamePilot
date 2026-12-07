(** Reader: the battle Check Status ([Y]) overlay and opponent species sprite
    matching.

    Pressing [Y] on the SV battle menu opens a fixed-position overlay showing
    the opponent's card (dark navy, top-centre) above the active player
    Pokémon's card (bright yellow, bottom-centre). The opponent's 2D species
    sprite sits at a fixed pixel box inside the top card on a uniform dark navy
    background, making species matching language-independent across all game
    languages. The header reads about (36, 52, 66) and the footer (255, 229, 3);
    a species' 160x160 sprite scores about 0.91 on its own card, other species
    0.56 at most. *)

type target = {
  name : string;  (** Species label returned when matched. *)
  template : string;  (** Uploaded daemon template id for this species. *)
}
(** One candidate species to match in the opponent sprite box. *)

val sprite_box : Switch.Native_box.t
(** The fixed 1080p pixel box containing the opponent's 2D species sprite. *)

val default_min_score : float
(** Minimum NCC score ([0.75]) required for a species match. *)

val probes : picture:Wire.box -> targets:target list -> Wire.probe_spec list
(** Open-card [Box_color] probes (top dark navy header, bottom yellow footer)
    plus one [core.template_ncc@1] probe per target in {!sprite_box}. *)

val is_open : Effects.measurements -> bool
(** [true] when both the top dark navy card header and bottom bright yellow card
    footer match the Check Status overlay. *)

val scores : Effects.measurements -> target list -> (string * float) list
(** Measured NCC scores for each target whose probe result is present. *)

val match_target :
  ?min_score:float ->
  Effects.measurements ->
  target list ->
  (string * float) option
(** The highest-scoring target meeting [min_score] (default
    {!default_min_score}) when {!is_open} holds; [None] otherwise. *)
