(** A sandwich's ingredients, as the fork's sandwich maker option gives them
    ([PokemonSV/Options/PokemonSV_SandwichMakerOption.cpp]) and its sandwich
    routine ([Programs/Sandwiches/PokemonSV_SandwichRoutines.cpp]) splits them
    into fillings and condiments. Only the Normal Encounter preset the Material
    Farmer uses is here. *)

type t = {
  fillings : (string * int) list;
      (** Each filling's slug and servings, sorted by slug. *)
  condiments : (string * int) list;
      (** Each condiment's slug and count, by slug: the order they are added. *)
}
(** A sandwich to make. *)

val normal_encounter : string list
(** The Normal Encounter sandwich preset: chorizo x4, banana x2, mayonnaise x3,
    whipped cream x1, one slug per serving. *)

val of_ingredients : string list -> t
(** Counts the slugs, a filling's ({!Filling.is_filling}) as servings, any other
    as a condiment. *)
