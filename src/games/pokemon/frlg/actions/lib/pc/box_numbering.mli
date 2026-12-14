(** Absolute PC box numbering for the box census ({!Box_census}): finds the
    unique walked box whose title wallpaper is Stars (Box 1,
    docs/design/frlg/FRLG-Shiny-Living-Dex.md), numbers all 14 boxes from it,
    and cross-checks every uniquely identifiable box title against the
    numbering. Pure; new, not in the fork. *)

type box_obs = {
  walked : int;  (** Walk order (0..13). *)
  stars : bool;  (** Whether {!Frlg_readers.Box_wallpaper.stars} matched. *)
  title : string option;
      (** Box title matched against {!candidates}, when any. *)
}
(** What the census observed on one walked box's title bar. *)

val candidates : Ace_presets.t -> string list
(** Every candidate box name across Boxes 1..14 (default ["BOX1"]..["BOX14"] and
    all ACE preset box names), sorted and deduplicated. *)

val resolve :
  Ace_presets.t -> box_obs list -> (int -> int, string * string) result
(** [Ok abs_of] maps walked box [w] (0..13) to its absolute box number (1..14).
    Returns [Error ("box_one_unread", msg)] if zero or more than one walked box
    showed Stars, or [Error ("box_numbers_disagree", msg)] if a walked box's
    title uniquely belongs to a different box than the Stars numbering gives. *)
