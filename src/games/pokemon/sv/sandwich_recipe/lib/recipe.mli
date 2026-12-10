(** A sandwich's ingredients, as the fork's sandwich maker option gives them
    (PokemonSV/Options/PokemonSV_SandwichMakerOption.cpp) and its
    [make_sandwich_option] (Programs/Sandwiches/PokemonSV_SandwichRoutines.cpp)
    splits them into fillings and condiments. Only the preset the Material
    Farmer uses is here: [BaseRecipe::non_shiny], the Normal Encounter sandwich.
*)

type t = {
  fillings : (string * int) list;
      (** Each filling's slug and servings, by slug (the fork's [std::map]). *)
  condiments : (string * int) list;
      (** Each condiment's slug and count, by slug: the order they are added. *)
}
(** A sandwich to make. *)

val normal_encounter : string list
(** The fork's [SandwichRecipe::non_shiny_normal]: chorizo x4, banana x2,
    mayonnaise x3, whipped cream x1, one slug per serving. *)

val of_ingredients : string list -> t
(** Counts the slugs, a filling's ({!Filling.is_filling}) as servings, any other
    as a condiment. *)

val shopping : t -> sandwiches:int -> (string * int) list
(** What [sandwiches] of the recipe take, fillings then condiments, each slug
    with its count. *)
