type how =
  | Encounter of Static_encounter_presses.trigger
  | Gift of Gift_dialog.t

type t = { species : string; place : string; how : how }

let encounter species place = { species; place; how = Encounter Talk }
let gift dialog species place = { species; place; how = Gift dialog }

let all =
  [
    encounter "articuno" "Seafoam Islands B4F";
    encounter "zapdos" "Power Plant";
    encounter "moltres" "Mt. Ember summit";
    encounter "mewtwo" "Cerulean Cave B1F";
    encounter "electrode" "Power Plant";
    {
      species = "snorlax";
      place = "Route 12 or Route 16";
      how = Encounter Poke_flute;
    };
    gift Dojo_ball "hitmonchan" "Saffron City Dojo";
    gift Dojo_ball "hitmonlee" "Saffron City Dojo";
    gift Fossil_scientist "omanyte" "Cinnabar Lab";
    gift Fossil_scientist "kabuto" "Cinnabar Lab";
    gift Fossil_scientist "aerodactyl" "Cinnabar Lab";
    gift Lapras_gift "lapras" "Silph Co. 7F";
    gift Eevee_ball "eevee" "Celadon Condominiums roof room";
  ]

let default_species = "zapdos"
let ids = List.map (fun t -> t.species) all
let find species = List.find_opt (fun t -> t.species = species) all

let how_text = function
  | Encounter Talk -> "a static encounter, started by talking to it"
  | Encounter Poke_flute -> "a static encounter, woken by the Poke Flute"
  | Gift Prize_counter -> "a Game Corner prize"
  | Gift Dojo_ball -> "a gift: talk to its Poke Ball and answer YES"
  | Gift Fossil_scientist ->
      "a gift: the revived fossil, from the scientist after a walk"
  | Gift Eevee_ball -> "a gift: take the Poke Ball"
  | Gift Lapras_gift -> "a gift: from the Silph employee"

let describe t = Printf.sprintf "%s (%s, %s)" t.species t.place (how_text t.how)
let encounter_checkpoint = "01-static-rng"
let gift_checkpoint = "02-gift-rng"

let checkpoint_of t =
  match t.how with
  | Encounter _ -> encounter_checkpoint
  | Gift _ -> gift_checkpoint

let unknown species =
  Printf.sprintf "target %s is not one of %s" species (String.concat ", " ids)

let wrong_kind ~action t =
  Printf.sprintf "target %s is not %s's: run its checkpoint, --from %s --to %s"
    (describe t) action (checkpoint_of t) (checkpoint_of t)

let resolve ~action ~wants species =
  match find species with
  | None -> Error (unknown species)
  | Some t -> (
      match wants t.how with
      | Some x -> Ok (t, x)
      | None -> Error (wrong_kind ~action t))

let encounter_of ~action species =
  resolve ~action
    ~wants:(function Encounter trigger -> Some trigger | Gift _ -> None)
    species

let gift_of ~action species =
  resolve ~action
    ~wants:(function Gift d -> Some d | Encounter _ -> None)
    species

let ( let* ) = Result.bind

let from_option ~options ~where ~resolve args =
  let* key = Json_field.string_opt ~where "species_option" args in
  let* species = Json_field.string ~where "species" args in
  match key with
  | None -> Ok (species, None)
  | Some key -> (
      let species =
        Option.value ~default:species (Run_options.find options key)
      in
      match resolve species with
      | Ok (_, x) -> Ok (species, Some x)
      | Error e -> Json_field.error "%s%s" where e)

let encounter_arg ~options ~where args =
  from_option ~options ~where ~resolve:(encounter_of ~action:"static_rng") args

let gift_arg ~options ~where args =
  from_option ~options ~where ~resolve:(gift_of ~action:"gift_rng") args
