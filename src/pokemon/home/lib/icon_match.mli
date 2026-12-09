(** Reader: which species is in a slot of HOME's box, by its icon ({!Box_icon})
    against the user's own icon templates ({!Icon_templates}): a species scores
    its best template's correlation, and reads only when it clears {!min_score}
    and beats every other species by {!min_margin}. A regional form, a gender's
    own icon or a species with no template reads unknown; a shiny copy mostly
    still reads. *)

type guess = {
  national_dex : int;
  score : float;  (** the species' best correlation, -1 to 1 *)
  margin : float;  (** how far it beats the runner-up species *)
}
(** The best species for a slot's icon. *)

(** What a slot holds. *)
type reading =
  | Empty  (** {!Box_view.empty} *)
  | Species of guess  (** a confident read *)
  | Unknown of guess option
      (** below {!min_score} or {!min_margin}; [None] when the window did not
          read or there are no templates *)

type t
(** Templates prepared for matching. *)

val prepare : Icon_templates.t list -> t
(** The templates, each normalized once; a flat one (no detail) is left out. *)

val size : t -> int
(** How many templates were kept. *)

val min_score : float
(** 0.70. *)

val min_margin : float
(** 0.10. *)

val ranked : t -> string -> (int * float) list
(** Each species' best score for a window ({!Box_icon.window}), best first. *)

val guess : t -> string -> guess option
(** The best species and its margin over the runner-up (its score plus one when
    it is the only species); [None] with no templates. *)

val decide : guess option -> reading
(** [Species] when the guess clears both thresholds, [Unknown] otherwise. *)

val read : t -> Effects.measurements -> Box_view.slot -> reading
(** The slot's reading: [Empty] by {!Box_view.empty}, otherwise {!decide} on its
    window's {!guess}. *)

val unless_misplaced :
  t -> Effects.measurements -> (int -> int option) -> int -> int option
(** [species slot] for a layout box's slot, unless the living dex's templates
    read it as another species: a copy in the wrong slot must not become that
    species' template. A form the living dex lacks reads unknown and is kept. *)

val reading_to_string : reading -> string
(** ["empty"], ["#0025 0.991, +0.412"] or ["unknown (#0026 0.564, +0.002)"]. *)
