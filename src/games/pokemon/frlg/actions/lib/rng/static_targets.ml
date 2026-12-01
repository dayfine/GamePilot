type t = {
  species : string;
  place : string;
  trigger : Static_encounter_presses.trigger;
}

let talk species place = { species; place; trigger = Talk }

let all =
  [
    talk "articuno" "Seafoam Islands B4F";
    talk "zapdos" "Power Plant";
    talk "moltres" "Mt. Ember summit";
    talk "mewtwo" "Cerulean Cave B1F";
    talk "electrode" "Power Plant";
    {
      species = "snorlax";
      place = "Route 12 or Route 16";
      trigger = Poke_flute;
    };
  ]

let ids = List.map (fun t -> t.species) all

let target_declared : Run_options.declared =
  {
    key = "target";
    value = One_of ids;
    presence = Optional;
    doc =
      "the static encounter to time for a shiny (default zapdos, the plan's)";
  }

let find species = List.find_opt (fun t -> t.species = species) all

let trigger_text : Static_encounter_presses.trigger -> string = function
  | Talk -> "started by talking to it"
  | Poke_flute -> "woken by the Poke Flute"

let describe t =
  Printf.sprintf "%s (%s, %s)" t.species t.place (trigger_text t.trigger)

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
      | Ok t -> Ok (species, Some t.trigger)
      | Error e -> Json_field.error "%s%s" where e)
