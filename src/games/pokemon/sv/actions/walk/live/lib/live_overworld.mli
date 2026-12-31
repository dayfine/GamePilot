(** The templates the overworld checkpoints' screens search for on the live
    effect handler. *)

type templates = {
  north : string;  (** The minimap's N ({!Sv_readers.Radar_north.template}). *)
  exit : string;  (** The map's exit hint ({!Sv_readers.Map_screen}). *)
  rotate : string;  (** The map's rotate hint ({!Sv_readers.Map_screen}). *)
  pokecenter : string;
      (** The map's Pokémon Center icon ({!Sv_readers.Map_pokecenter_icons}). *)
  fast_travel : string;
      (** The map's fast-travel icon ({!Sv_readers.Map_fast_travel_icons}). *)
  gym_ice : string;
      (** The minimap's Ice Gym badge ({!Sv_readers.Minimap_gym_icon}). *)
  objective_marker : string;
      (** An objective's minimap marker
          ({!Sv_readers.Minimap_objective_marker}). *)
  wild_ball : string;
      (** A wild battle's ball button ({!Sv_readers.Wild_ball_button}). *)
}
(** The template PNGs. *)

val read_templates : language:string -> (templates, string) result
(** Read them from the repo, the map's rotate hint in the game's language (its
    tag, {!Sv_readers.Map_screen.rotate_template}). *)

val read_pokecenter_icons :
  picture:Wire.box ->
  templates ->
  unit ->
  Sv_readers.Map_pokecenter_icons.icon list option
(** {!Sv_readers.Map_pokecenter_icons.read} on a fresh frame that shows the map
    too, its probe held only for that read; [None] when no map frame comes. *)

val read_fast_travel_icons :
  picture:Wire.box ->
  templates ->
  unit ->
  Sv_readers.Map_fast_travel_icons.icon list option
(** {!Sv_readers.Map_fast_travel_icons.read_away_from_centres} on a fresh frame
    that shows the map too, its probes held only for that read; [None] when no
    map frame comes. *)
