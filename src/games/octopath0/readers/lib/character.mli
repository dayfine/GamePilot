(** A character whose name the readers can look for. The library knows none: a
    program says who is in its party ({!Party_cast}). *)

type t = {
  name : string;  (** The name as the game writes it. *)
  pictures : string;
      (** The folder of the name's pictures, under the language's [characters/].
      *)
}
(** A character. *)
