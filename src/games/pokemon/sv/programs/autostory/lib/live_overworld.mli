(** What the overworld checkpoints read on the live effect handler: the
    templates their screens search for, and a frame newer than the inputs. *)

type templates = {
  north : string;  (** The minimap's N ({!Sv_readers.Radar_north.template}). *)
  exit : string;  (** The map's exit hint ({!Sv_readers.Map_screen}). *)
  rotate : string;  (** The map's rotate hint ({!Sv_readers.Map_screen}). *)
}
(** The template PNGs. *)

val read_templates : unit -> (templates, string) result
(** Read them from the repo. *)

val fresh : unit -> Effects.measurements option
(** The first frame read after now, within 500 ms; else the last one. *)
