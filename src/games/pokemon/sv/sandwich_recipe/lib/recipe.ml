type t = { fillings : (string * int) list; condiments : (string * int) list }

let normal_encounter =
  [
    "chorizo";
    "chorizo";
    "chorizo";
    "chorizo";
    "banana";
    "banana";
    "mayonnaise";
    "mayonnaise";
    "mayonnaise";
    "whipped-cream";
  ]

(* Each distinct slug with its count, sorted by slug as a [std::map] keeps
   them. *)
let counts slugs =
  List.sort_uniq String.compare slugs
  |> List.map (fun slug ->
         (slug, List.length (List.filter (String.equal slug) slugs)))

let of_ingredients slugs =
  let fillings, condiments = List.partition Filling.is_filling slugs in
  { fillings = counts fillings; condiments = counts condiments }

let shopping recipe ~sandwiches =
  List.map
    (fun (slug, n) -> (slug, n * sandwiches))
    (recipe.fillings @ recipe.condiments)
