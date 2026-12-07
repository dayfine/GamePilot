(** The templates the overworld checkpoints' screens search for on the live
    effect handler. *)

type templates = {
  north : string;  (** The minimap's N ({!Sv_readers.Radar_north.template}). *)
  exit : string;  (** The map's exit hint ({!Sv_readers.Map_screen}). *)
  rotate : string;  (** The map's rotate hint ({!Sv_readers.Map_screen}). *)
  pokecenter : string;
      (** The map's Pokémon Center icon ({!Sv_readers.Map_pokecenter_icons}). *)
}
(** The template PNGs. *)

val read_templates : language:string -> (templates, string) result
(** Read them from the repo, the map's rotate hint in the game's language (its
    tag, {!Sv_readers.Map_screen.rotate_template}). *)
