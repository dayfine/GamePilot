type prize = { row : int; coins : int }
type how = Prize of prize | Dialog of Gift_dialog.t
type t = { species : string; place : string; how : how }

let prize_room = "Celadon Game Corner prize room"
let oaks_lab = "Professor Oak's lab, Pallet Town"
let gift dialog species place = { species; place; how = Dialog dialog }

type price = { prize : string; coins : int }

(* FireRed's prices (CeladonCity_GameCorner_PrizeRoom); the rows are
   Game_corner.fire_red_prizes's. *)
let prices =
  [
    { prize = "abra"; coins = 180 };
    { prize = "clefairy"; coins = 500 };
    { prize = "dratini"; coins = 2800 };
    { prize = "scyther"; coins = 5500 };
    { prize = "porygon"; coins = 9999 };
  ]

let prize row species =
  List.find_map
    (fun p ->
      if p.prize = species then
        Some
          { species; place = prize_room; how = Prize { row; coins = p.coins } }
      else None)
    prices

let prizes =
  List.filter_map Fun.id (List.mapi prize Game_corner.fire_red_prizes)

let all =
  prizes
  @ [
      gift Dojo_ball "hitmonchan" "Saffron City Dojo";
      gift Dojo_ball "hitmonlee" "Saffron City Dojo";
      gift Fossil_scientist "omanyte" "Cinnabar Lab";
      gift Fossil_scientist "kabuto" "Cinnabar Lab";
      gift Fossil_scientist "aerodactyl" "Cinnabar Lab";
      gift Lapras_gift "lapras" "Silph Co. 7F";
      gift Eevee_ball "eevee" "Celadon Condominiums roof room";
      gift Starter_ball "bulbasaur" oaks_lab;
      gift Starter_ball "squirtle" oaks_lab;
      gift Starter_ball "charmander" oaks_lab;
      gift Egg_gentleman "togepi" "Five Island's Water Labyrinth";
    ]

let ids = List.map (fun t -> t.species) all

let target_declared : Run_options.declared =
  {
    key = "target";
    value = One_of ids;
    presence = Optional;
    doc =
      "the gift or Game Corner prize to claim shiny (default hitmonchan, the \
       plan's)";
  }

let find species = List.find_opt (fun t -> t.species = species) all

let dialog t =
  match t.how with Prize _ -> Gift_dialog.Prize_counter | Dialog d -> d

let prize_row t = match t.how with Prize p -> p.row | Dialog _ -> 0

let how_text = function
  | Prize p -> Printf.sprintf "a prize for %d coins" p.coins
  | Dialog Prize_counter -> "a Game Corner prize"
  | Dialog Dojo_ball -> "talk to its Poke Ball and answer YES"
  | Dialog Fossil_scientist -> "the revived fossil, from the scientist"
  | Dialog Eevee_ball -> "take the Poke Ball"
  | Dialog Lapras_gift -> "from the Silph employee"
  | Dialog Starter_ball -> "its ball on Oak's table, from south of it"
  | Dialog Egg_gentleman ->
      "an egg from the gentleman, the lead at friendship 255"

let describe t = Printf.sprintf "%s (%s, %s)" t.species t.place (how_text t.how)
let of_species = Target_option.resolve ~ids ~find
let arg = Target_option.arg ~ids ~find
