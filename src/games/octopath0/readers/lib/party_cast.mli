(** The characters to look for, by where their names are read; each needs that
    picture of its name ({!Screen_template}). *)

type t = {
  members : Character.t list;  (** The party's eight, on the menu's cards. *)
  actors : Character.t list;
      (** Those told by name when their battle turn opens. *)
  healers : Character.t list;  (** Those the recovery page lists. *)
}
(** A party's cast. *)
