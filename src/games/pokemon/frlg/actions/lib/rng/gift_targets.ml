type prize = { row : int; coins : int }
type how = Prize of prize | Dialog of Gift_dialog.t
type t = { species : string; place : string; how : how }

let prize_room = "Celadon Game Corner prize room"
let prize species p = { species; place = prize_room; how = Prize p }
let gift dialog species place = { species; place; how = Dialog dialog }

(* FireRed's prize rows and prices (CeladonCity_GameCorner_PrizeRoom). *)
let all =
  [
    prize "abra" { row = 0; coins = 180 };
    prize "clefairy" { row = 1; coins = 500 };
    prize "dratini" { row = 2; coins = 2800 };
    prize "scyther" { row = 3; coins = 5500 };
    prize "porygon" { row = 4; coins = 9999 };
    gift Dojo_ball "hitmonchan" "Saffron City Dojo";
    gift Dojo_ball "hitmonlee" "Saffron City Dojo";
    gift Fossil_scientist "omanyte" "Cinnabar Lab";
    gift Fossil_scientist "kabuto" "Cinnabar Lab";
    gift Fossil_scientist "aerodactyl" "Cinnabar Lab";
    gift Lapras_gift "lapras" "Silph Co. 7F";
    gift Eevee_ball "eevee" "Celadon Condominiums roof room";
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
  | Prize p -> Printf.sprintf "prize row %d for %d coins" p.row p.coins
  | Dialog Prize_counter -> "a Game Corner prize"
  | Dialog Dojo_ball -> "talk to its Poke Ball and answer YES"
  | Dialog Fossil_scientist -> "the revived fossil, from the scientist"
  | Dialog Eevee_ball -> "take the Poke Ball"
  | Dialog Lapras_gift -> "from the Silph employee"

let describe t = Printf.sprintf "%s (%s, %s)" t.species t.place (how_text t.how)

let of_species species =
  Option.to_result (find species)
    ~none:
      (Printf.sprintf "target %s is not one of %s" species
         (String.concat ", " ids))

let ( let* ) = Result.bind

let arg ~options ~where args =
  let* key = Json_field.string_opt ~where "species_option" args in
  let* species = Json_field.string ~where "species" args in
  match key with
  | None -> Ok (species, None)
  | Some key -> (
      let species =
        Option.value ~default:species (Run_options.find options key)
      in
      match of_species species with
      | Ok t -> Ok (species, Some t)
      | Error e -> Json_field.error "%s%s" where e)
