(** Reader: which region's map the map app shows, right after R switches it
    (1080p), by the ground at the region's anchor. A region reads only while the
    map app shows ({!Map_screen}): the ground's colours alone are also those of
    menus, grass, rock and snow. Kitakami's map away from its anchor reads as
    none.

    Not in the fork, whose fly (PokemonSV_WorldNavigation.cpp) stays on one map.
*)

(** A region's map. *)
type t =
  | Paldea  (** The grey crater: Paldea's map after a switch. *)
  | Kitakami  (** The pale Crystal Pool: Kitakami's map after a switch. *)
  | Blueberry  (** The teal Terarium: Blueberry's map. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two patches' colours; {!read} also needs {!Map_screen.probes}. *)

val read : Effects.measurements -> t option
(** The region both patches show; [None] when they disagree or show none, or no
    map app shows. *)
