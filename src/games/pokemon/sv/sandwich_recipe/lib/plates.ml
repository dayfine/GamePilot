let game_order =
  [
    "hamburger";
    "rice";
    "noodles";
    "smoked-fillet";
    "fried-fillet";
    "cucumber";
    "pickle";
    "tofu";
    "chorizo";
    "herbed-sausage";
    "potato-tortilla";
    "klawf-stick";
    "lettuce";
    "tomato";
    "onion";
    "red-onion";
    "green-bell-pepper";
    "red-bell-pepper";
    "yellow-bell-pepper";
    "avocado";
    "bacon";
    "ham";
    "prosciutto";
    "cheese";
    "banana";
    "strawberry";
    "apple";
    "kiwi";
    "pineapple";
    "jalape\xc3\xb1o";
    "watercress";
    "potato-salad";
    "egg";
    "basil";
    "cherry-tomatoes";
  ]

let rank slug =
  let rec go i = function
    | [] -> 0
    | s :: rest -> if String.equal s slug then i else go (i + 1) rest
  in
  go 0 game_order

let sorted_fillings (recipe : Recipe.t) =
  List.stable_sort
    (fun a b -> compare (rank a) (rank b))
    (List.map fst recipe.fillings)

let filling slug =
  match Filling.find slug with
  | None -> Error (Printf.sprintf "%s is no sandwich filling" slug)
  | Some f when f.servings_per_plate = 0 ->
      Error (Printf.sprintf "%s goes on no plate" slug)
  | Some f -> Ok f

let amounts_of (f : Filling.t) servings =
  let per_plate = f.servings_per_plate in
  let full =
    List.init (servings / per_plate) (fun _ -> per_plate * f.pieces_per_serving)
  in
  let rest = servings mod per_plate in
  full @ if rest = 0 then [] else [ rest * f.pieces_per_serving ]

let filling_amounts (recipe : Recipe.t) slug =
  Result.map
    (fun f -> amounts_of f (List.assoc slug recipe.fillings))
    (filling slug)

let plate_amounts (recipe : Recipe.t) =
  let add acc slug =
    match (acc, filling_amounts recipe slug) with
    | Ok plates, Ok more -> Ok (plates @ more)
    | (Error _ as e), _ | _, (Error _ as e) -> e
  in
  List.fold_left add (Ok []) (sorted_fillings recipe)

let pieces_to_place slug ~servings =
  Result.map
    (fun (f : Filling.t) -> f.pieces_per_serving * servings)
    (filling slug)

type side = Centre | Left | Right
type plate_target = { side : side; r_presses : int; box : Wire.box }

let centre_plate : Wire.box = { x = 0.455; y = 0.130; w = 0.090; h = 0.030 }
let left_plate : Wire.box = { x = 0.190; y = 0.136; w = 0.096; h = 0.031 }
let right_plate : Wire.box = { x = 0.715; y = 0.140; w = 0.108; h = 0.033 }

(* Plates past the right one are paged to the left spot with R. *)
let first_paged_plate = 3
let last_paged_plate = 6

let plate_target i =
  match i with
  | 0 -> Ok { side = Centre; r_presses = 0; box = centre_plate }
  | 1 -> Ok { side = Left; r_presses = 0; box = left_plate }
  | 2 -> Ok { side = Right; r_presses = 0; box = right_plate }
  | i when i >= first_paged_plate && i <= last_paged_plate ->
      Ok { side = Left; r_presses = i - 2; box = left_plate }
  | i ->
      Error
        (Printf.sprintf "no plate %d on screen (0 to %d)" i last_paged_plate)

let plate_indices ~plate_order slug =
  let found =
    List.concat
      (List.mapi
         (fun i s -> if String.equal s slug then [ i ] else [])
         plate_order)
  in
  match (found, plate_order) with
  | [], [ _ ] -> Ok [ 0 ]
  | [], _ -> Error (Printf.sprintf "no plate label reads %s" slug)
  | found, _ -> Ok found
