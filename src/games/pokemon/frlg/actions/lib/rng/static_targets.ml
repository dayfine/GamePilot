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
    { species = "ho-oh"; place = "Navel Rock summit"; trigger = Walk_up };
    talk "lugia" "Navel Rock base";
    talk "deoxys" "Birth Island";
    {
      species = "snorlax";
      place = "Route 12 or Route 16";
      trigger = Poke_flute;
    };
  ]

(* The beast the starter decides (pokefirered's GetRoamerSpecies): Raikou for
   Squirtle, Entei for Bulbasaur, Suicune for Charmander. *)
let roamers =
  List.map
    (fun species ->
      {
        species;
        place = "anywhere in Kanto, released by Celio";
        trigger = Give_sapphire;
      })
    [ "raikou"; "entei"; "suicune" ]

let ids = List.map (fun t -> t.species) all
let roamer_ids = List.map (fun t -> t.species) roamers

let target_declared : Run_options.declared =
  {
    key = "target";
    value = One_of ids;
    presence = Optional;
    doc =
      "the static encounter to time for a shiny (default zapdos, the plan's)";
  }

let roamer_target_declared : Run_options.declared =
  {
    key = "target";
    value = One_of roamer_ids;
    presence = Optional;
    doc =
      "the roaming legendary the save's starter gives (Squirtle: raikou, \
       Bulbasaur: entei, Charmander: suicune; default raikou, the plan's)";
  }

let find species = List.find_opt (fun t -> t.species = species) (all @ roamers)

let trigger_text : Static_encounter_presses.trigger -> string = function
  | Talk -> "started by talking to it"
  | Poke_flute -> "woken by the Poke Flute"
  | Walk_up -> "started by stepping up to it"
  | Give_sapphire -> "found on Route 1 after the Sapphire is given"

let describe t =
  Printf.sprintf "%s (%s, %s)" t.species t.place (trigger_text t.trigger)

let of_species = Target_option.resolve ~ids:(ids @ roamer_ids) ~find

let arg ~options ~where args =
  Result.map
    (fun (species, t) -> (species, Option.map (fun t -> t.trigger) t))
    (Target_option.arg ~ids:(ids @ roamer_ids) ~find ~options ~where args)
