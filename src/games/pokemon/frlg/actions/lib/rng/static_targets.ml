type t = {
  species : string;
  level : int;
  place : string;
  trigger : Static_encounter_presses.trigger;
}

let bird_level = 50
let legendary_level = 70
let electrode_level = 34
let deoxys_level = 30
let snorlax_level = 30
let talk species level place = { species; level; place; trigger = Talk }

let all =
  [
    talk "articuno" bird_level "Seafoam Islands B4F";
    talk "zapdos" bird_level "Power Plant";
    talk "moltres" bird_level "Mt. Ember summit";
    {
      species = "mewtwo";
      level = legendary_level;
      place = "Cerulean Cave B1F";
      trigger = Talk_then_a;
    };
    talk "electrode" electrode_level "Power Plant";
    {
      species = "ho-oh";
      level = legendary_level;
      place = "Navel Rock summit";
      trigger = Walk_up;
    };
    talk "lugia" legendary_level "Navel Rock base";
    talk "deoxys" deoxys_level "Birth Island";
    {
      species = "snorlax";
      level = snorlax_level;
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
        level = Frlg_rng.Pokemon_generation.roamer_level;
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
  | Talk_then_a -> "started by the A on its cry after talking to it"
  | Give_sapphire -> "found on Route 1 after the Sapphire is given"

let describe t =
  Printf.sprintf "%s (%s, %s)" t.species t.place (trigger_text t.trigger)

let of_species = Target_option.resolve ~ids:(ids @ roamer_ids) ~find

let arg ~options ~where args =
  Result.map
    (fun (species, t) -> (species, Option.map (fun t -> t.trigger) t))
    (Target_option.arg ~ids:(ids @ roamer_ids) ~find ~options ~where args)

let stats_species ~options species =
  match (species, Wild_rng_plan.version_of_options options) with
  | "deoxys", "leafgreen" -> "deoxys-defense"
  | "deoxys", _ -> "deoxys-attack"
  | _ -> species

(* Args that do not read are reported by [arg]'s caller, not here. *)
let hunt_kind ~options args : Hunt_defaults.kind =
  match arg ~options ~where:"" args with
  | Ok (_, Some trigger) when Static_encounter_presses.roaming trigger ->
      Roaming
  | Ok _ | Error _ -> Static

(* The plan's chipper worked out against the foe the target generates. *)
let chip_policy ~log species chipper
    (pokemon : Frlg_rng.Pokemon_generation.result) =
  match (chipper, find species) with
  | Some c, Some t ->
      let foe : Catch_chip_plan.foe =
        { species; level = t.level; nature = pokemon.nature; ivs = pokemon.ivs }
      in
      fun (policy : Pokemon_catch.Catch_state.policy) ->
        Catch_chip_plan.apply ~log ~ball:policy.ball_name c foe policy
  | _ -> Fun.id

(* A miss's stats are not known yet, so 0 IVs and a neutral nature stand in. *)
let no_ivs : Frlg_rng.Pokemon_generation.ivs =
  { hp = 0; attack = 0; defense = 0; spatk = 0; spdef = 0; speed = 0 }

let miss_catch ~log ~species ~chipper ~catch_mode
    (policy : Pokemon_catch.Catch_state.policy) =
  match ((catch_mode : Wild_rng_plan.catch_mode), chipper, find species) with
  | Throw_only, Some c, Some t ->
      let foe : Catch_chip_plan.foe =
        { species; level = t.level; nature = 0; ivs = no_ivs }
      in
      Catch_chip_plan.apply ~log ~ball:policy.ball_name c foe policy
  | _ -> policy

let check_misses_found ~where ~catch_misses ~visual_shiny_check =
  if catch_misses || visual_shiny_check then Ok ()
  else Json_field.error "%scatch_misses false needs visual_shiny_check" where

let read_shiny_ball_row ~where ~cal_ball_row ~park_on_shiny args =
  match Json_field.string_opt ~where "shiny_ball_row" args with
  | Error e -> Error e
  | Ok None -> Ok None
  | Ok (Some "cal") when park_on_shiny ->
      Json_field.error "%sshiny_ball_row catches the shiny park_on_shiny parks"
        where
  | Ok (Some "cal") -> Ok cal_ball_row
  | Ok (Some other) ->
      Json_field.error "%sshiny_ball_row %S is not \"cal\"" where other

let rng_target ~log ~species ~chipper (tgt : Frlg_rng.Gift_target.t) :
    Rng_calibrated_steps.rng_target =
  {
    seed = tgt.seed;
    table_delay_ms = tgt.table_delay_ms;
    advance = tgt.advance;
    timings = tgt.timings;
    description = Frlg_rng.Gift_target.describe tgt;
    adapt_policy = chip_policy ~log species chipper tgt.pokemon;
  }
