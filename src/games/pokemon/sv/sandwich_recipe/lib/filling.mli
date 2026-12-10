(** A sandwich filling's pieces and plates and where its pieces go on the bread,
    ported from the fork's [FillingsCoordinates]
    (PokemonSV/Resources/PokemonSV_FillingsCoordinates.h): the same table and
    the same placement boxes. The fork writes out each layout's boxes for 1 to 6
    servings; here each layout builds them by the rule the fork's lists follow,
    with the same boxes in the same order. *)

(** How a filling's pieces are laid out on the bread (the fork's four maps). *)
type layout =
  | Flat_circle
      (** [flatCircleFilling]: three pieces a serving, left, centre, right. *)
  | Big_single
      (** [bigSingleFilling]: one piece a serving, left and right in turn, the
          last of an odd count in the centre. *)
  | Four_pieces  (** [fourPiecesFilling]: basil's four pieces a serving. *)
  | Cherry_tomato
      (** [cherryTomatoCustom]: four rows of three, then the flat circle's. *)

type t = {
  name : string;  (** The fork's slug, as the sprite table names it. *)
  pieces_per_serving : int;
  servings_per_plate : int;
  layout : layout;
}
(** One filling. *)

val all : t list
(** Every filling of the fork's table, in its order (baguette first: 0 pieces, 0
    servings a plate; the fork never puts it on a sandwich). *)

val find : string -> t option
(** The filling of that slug; [None] for a condiment or an unknown slug. *)

val is_filling : string -> bool
(** Whether the slug is a filling's (the fork's [ALL_SANDWICH_FILLINGS_SLUGS]);
    any other ingredient is a condiment. *)

val max_servings : int
(** 6: the most servings the fork has placement boxes for. *)

val placement : t -> servings:int -> (Wire.box list, string) result
(** The boxes the hand drops each piece in, in order, for that many servings of
    the filling: [pieces_per_serving * servings] boxes. An [Error] for servings
    outside 1 to {!max_servings} (the fork's [map::at] throws). *)
