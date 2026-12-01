(** The templates the overworld checkpoints' screens search for on the live
    effect handler. *)

type templates = {
  north : string;  (** The minimap's N ({!Sv_readers.Radar_north.template}). *)
  exit : string;  (** The map's exit hint ({!Sv_readers.Map_screen}). *)
  rotate : string;  (** The map's rotate hint ({!Sv_readers.Map_screen}). *)
}
(** The template PNGs. *)

val read_templates : unit -> (templates, string) result
(** Read them from the repo. *)
