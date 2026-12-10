type layout = Flat_circle | Big_single | Four_pieces | Cherry_tomato

type t = {
  name : string;
  pieces_per_serving : int;
  servings_per_plate : int;
  layout : layout;
}

let max_servings = 6

(* The bread's three drop spots, left to right. *)
let left : Wire.box = { x = 0.386; y = 0.507; w = 0.060; h = 0.055 }
let centre : Wire.box = { x = 0.470; y = 0.507; w = 0.060; h = 0.055 }
let right : Wire.box = { x = 0.554; y = 0.507; w = 0.060; h = 0.055 }
let flat_serving = [ left; centre; right ]

let four_serving : Wire.box list =
  [
    { x = 0.344; y = 0.498; w = 0.064; h = 0.052 };
    { x = 0.424; y = 0.498; w = 0.064; h = 0.053 };
    { x = 0.504; y = 0.498; w = 0.061; h = 0.055 };
    { x = 0.573; y = 0.475; w = 0.076; h = 0.072 };
  ]

(* Cherry tomatoes' first four servings, one row of three each; a fifth and
   sixth serving go on the flat circle's spots. *)
let cherry_rows : Wire.box list =
  flat_serving
  @ [
      { x = 0.382; y = 0.466; w = 0.064; h = 0.053 };
      { x = 0.468; y = 0.467; w = 0.064; h = 0.050 };
      { x = 0.551; y = 0.463; w = 0.064; h = 0.056 };
      { x = 0.339; y = 0.484; w = 0.059; h = 0.055 };
      { x = 0.428; y = 0.486; w = 0.060; h = 0.056 };
      { x = 0.528; y = 0.484; w = 0.063; h = 0.058 };
      { x = 0.412; y = 0.462; w = 0.062; h = 0.067 };
      { x = 0.495; y = 0.459; w = 0.061; h = 0.064 };
      { x = 0.578; y = 0.464; w = 0.061; h = 0.056 };
    ]

let cherry_row_servings = 4
let repeat n boxes = List.concat (List.init n (fun _ -> boxes))
let take n l = List.filteri (fun i _ -> i < n) l

let big_single servings =
  repeat (servings / 2) [ left; right ]
  @ if servings mod 2 = 1 then [ centre ] else []

let cherry servings =
  let rows = min servings cherry_row_servings in
  take (rows * List.length flat_serving) cherry_rows
  @ repeat (servings - rows) flat_serving

let placement filling ~servings =
  if servings < 1 || servings > max_servings then
    Error
      (Printf.sprintf "no placement for %d servings of %s (1 to %d)" servings
         filling.name max_servings)
  else
    Ok
      (match filling.layout with
      | Flat_circle -> repeat servings flat_serving
      | Big_single -> big_single servings
      | Four_pieces -> repeat servings four_serving
      | Cherry_tomato -> cherry servings)

let flat name ~per_plate =
  {
    name;
    pieces_per_serving = 3;
    servings_per_plate = per_plate;
    layout = Flat_circle;
  }

let big name =
  { name; pieces_per_serving = 1; servings_per_plate = 1; layout = Big_single }

let all =
  [
    {
      name = "baguette";
      pieces_per_serving = 0;
      servings_per_plate = 0;
      layout = Flat_circle;
    };
    flat "lettuce" ~per_plate:1;
    flat "tomato" ~per_plate:1;
    {
      name = "cherry-tomatoes";
      pieces_per_serving = 3;
      servings_per_plate = 3;
      layout = Cherry_tomato;
    };
    flat "cucumber" ~per_plate:2;
    flat "pickle" ~per_plate:2;
    flat "onion" ~per_plate:2;
    flat "red-onion" ~per_plate:2;
    flat "green-bell-pepper" ~per_plate:2;
    flat "red-bell-pepper" ~per_plate:2;
    flat "yellow-bell-pepper" ~per_plate:2;
    flat "avocado" ~per_plate:2;
    flat "bacon" ~per_plate:1;
    flat "ham" ~per_plate:2;
    flat "prosciutto" ~per_plate:2;
    flat "chorizo" ~per_plate:2;
    flat "herbed-sausage" ~per_plate:2;
    big "hamburger";
    flat "klawf-stick" ~per_plate:1;
    flat "smoked-fillet" ~per_plate:1;
    big "fried-fillet";
    flat "egg" ~per_plate:1;
    big "potato-tortilla";
    flat "tofu" ~per_plate:1;
    big "rice";
    big "noodles";
    big "potato-salad";
    flat "cheese" ~per_plate:1;
    flat "banana" ~per_plate:2;
    flat "strawberry" ~per_plate:2;
    flat "apple" ~per_plate:2;
    flat "kiwi" ~per_plate:2;
    flat "pineapple" ~per_plate:2;
    flat "jalape\xc3\xb1o" ~per_plate:2;
    flat "watercress" ~per_plate:2;
    {
      name = "basil";
      pieces_per_serving = 4;
      servings_per_plate = 1;
      layout = Four_pieces;
    };
  ]

let find name = List.find_opt (fun f -> f.name = name) all
let is_filling name = Option.is_some (find name)
