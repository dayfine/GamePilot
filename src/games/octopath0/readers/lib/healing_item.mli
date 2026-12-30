(** Items that heal one member outside battle, by what they do. *)

(** An item. *)
type t =
  | Sp_plum  (** 恢復SP的李子: 40 SP for one member. *)
  | Revive_olive  (** 復活的橄欖: revives one member. *)

val name : t -> string
(** Its name in the Traditional Chinese game. *)

val all : t list
(** Both. *)
