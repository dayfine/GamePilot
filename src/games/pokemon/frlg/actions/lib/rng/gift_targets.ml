type t = { species : string; place : string; dialog : Gift_dialog.t }

let prize_room = "Celadon Game Corner prize room"
let oaks_lab = "Professor Oak's lab, Pallet Town"
let gift dialog species place = { species; place; dialog }

(* Every prize of either game; which one sells it, on which row and for how many
   coins is {!Game_corner}'s. *)
let prizes = [ "abra"; "clefairy"; "dratini"; "scyther"; "pinsir"; "porygon" ]

let all =
  List.map (fun species -> gift Prize_counter species prize_room) prizes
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

let how_text : Gift_dialog.t -> string = function
  | Prize_counter -> "a Game Corner prize"
  | Dojo_ball -> "talk to its Poke Ball and answer YES"
  | Fossil_scientist -> "the revived fossil, from the scientist"
  | Eevee_ball -> "take the Poke Ball"
  | Lapras_gift -> "from the Silph employee"
  | Starter_ball -> "its ball on Oak's table, from south of it"

let describe t =
  Printf.sprintf "%s (%s, %s)" t.species t.place (how_text t.dialog)

let of_species = Target_option.resolve ~ids ~find
let arg = Target_option.arg ~ids ~find
