type entry_mode = Ramanas_slate_chamber | Standing_at_encounter
type trigger_kind = Direct_no_pokemon_model | Timeline_single_confirm

type fallback_mode =
  | No_fallback
  | Reidentify_1pk
  | Doorway_0pk_reidentify of { npcs : int }

type timeline_config = {
  npcs : int;
  pokemon_models : int;
  white_delay_seconds : float;
  advance_delay : int;
  opening_advances : int;
  timeline_buffer : int option;
}

type t = {
  id : string;
  template : Static_encounter.template;
  base_stats : Static_encounter.base_stats;
  entry_mode : entry_mode;
  default_trigger : trigger_kind;
  advances_after_accept : int;
  advances_after_chamber_confirm : int;
  save_spot : string;
  timeline : timeline_config;
  fallback : fallback_mode;
}

type encounter_defaults = {
  standard_ability : int;
  hidden_ability : int;
  genderless : int;
  always_female : int;
  always_male : int;
  half_female : int;
  legendary_ivs : int;
  default_delay : int;
  groudon_delay : int;
  lake_delay : int;
  regigigas_delay : int;
  rotom_delay : int;
  default_chamber_delay : int;
  groudon_chamber_delay : int;
  heatran_doorway_npcs : int;
}

type encounter_levels = {
  ramanas : int;
  lake : int;
  spear_pillar : int;
  arceus : int;
  rotom : int;
}

let defaults =
  {
    standard_ability = 3;
    hidden_ability = 2;
    genderless = 255;
    always_female = 254;
    always_male = 0;
    half_female = 127;
    legendary_ivs = 3;
    default_delay = 84;
    groudon_delay = 86;
    lake_delay = 85;
    regigigas_delay = 85;
    rotom_delay = 89;
    default_chamber_delay = 85;
    groudon_chamber_delay = 87;
    heatran_doorway_npcs = 17;
  }

let levels =
  { ramanas = 70; lake = 50; spear_pillar = 47; arceus = 80; rotom = 15 }

let ramanas_save_spot =
  "Ramanas Park slate room, facing the camera, before inserting the slate"

let chamber_timeline =
  {
    npcs = 1;
    pokemon_models = 1;
    white_delay_seconds = 0.0;
    advance_delay = 0;
    opening_advances = 0;
    timeline_buffer = None;
  }

let direct_timeline =
  {
    npcs = 1;
    pokemon_models = 0;
    white_delay_seconds = 0.0;
    advance_delay = 0;
    opening_advances = 0;
    timeline_buffer = None;
  }

type timeline_buffers = {
  standard : int;
  regigigas : int;
  arceus : int;
  heatran : int;
}

let buffers = { standard = 110; regigigas = 200; arceus = 220; heatran = 300 }

let mt_coronet_timeline =
  {
    npcs = 1;
    pokemon_models = 1;
    white_delay_seconds = 2.0;
    advance_delay = 0;
    opening_advances = 2;
    timeline_buffer = Some buffers.standard;
  }

let turnback_timeline =
  {
    npcs = 1;
    pokemon_models = 1;
    white_delay_seconds = 2.0;
    advance_delay = 2;
    opening_advances = 2;
    timeline_buffer = Some buffers.standard;
  }

let regigigas_timeline =
  { mt_coronet_timeline with timeline_buffer = Some buffers.regigigas }

let heatran_timeline =
  { mt_coronet_timeline with timeline_buffer = Some buffers.heatran }

let arceus_timeline =
  {
    npcs = 1;
    pokemon_models = 1;
    white_delay_seconds = 30.0;
    advance_delay = 0;
    opening_advances = 2;
    timeline_buffer = Some buffers.arceus;
  }

let make ~id ~species ~level ~guaranteed_ivs ~ability_kind ~gender_ratio
    ~base_stats ~entry_mode ?(default_trigger = Timeline_single_confirm)
    ?(advances_after_accept = defaults.default_delay)
    ?(advances_after_chamber_confirm = defaults.default_chamber_delay)
    ~save_spot ~timeline ?(fallback = No_fallback) () =
  {
    id;
    template =
      {
        species;
        level;
        guaranteed_ivs;
        ability_kind;
        gender_ratio;
        shiny_locked = false;
      };
    base_stats;
    entry_mode;
    default_trigger;
    advances_after_accept;
    advances_after_chamber_confirm;
    save_spot;
    timeline;
    fallback;
  }

let ramanas_single ~id ~species ?(gender_ratio = defaults.genderless)
    ?(advances_after_accept = defaults.default_delay)
    ?(advances_after_chamber_confirm = defaults.default_chamber_delay)
    base_stats =
  make ~id ~species ~level:levels.ramanas ~guaranteed_ivs:defaults.legendary_ivs
    ~ability_kind:defaults.standard_ability ~gender_ratio ~base_stats
    ~entry_mode:Ramanas_slate_chamber ~advances_after_accept
    ~advances_after_chamber_confirm ~save_spot:ramanas_save_spot
    ~timeline:chamber_timeline ()

let ramanas_hidden ~id ~species base_stats =
  make ~id ~species ~level:levels.ramanas ~guaranteed_ivs:defaults.legendary_ivs
    ~ability_kind:defaults.hidden_ability ~gender_ratio:defaults.genderless
    ~base_stats ~entry_mode:Ramanas_slate_chamber ~save_spot:ramanas_save_spot
    ~timeline:chamber_timeline ()

let sinnoh ~id ~species ~level ?(guaranteed_ivs = defaults.legendary_ivs)
    ?(gender_ratio = defaults.genderless)
    ?(default_trigger = Timeline_single_confirm)
    ?(advances_after_accept = defaults.default_delay) ~save_spot ~timeline
    ?(fallback = No_fallback) base_stats =
  make ~id ~species ~level ~guaranteed_ivs
    ~ability_kind:defaults.standard_ability ~gender_ratio ~base_stats
    ~entry_mode:Standing_at_encounter ~default_trigger ~advances_after_accept
    ~save_spot ~timeline ~fallback ()

let spear_pillar_spot =
  "Mt. Coronet, in front of the door up to Spear Pillar (post-game)"

let all =
  [
    ramanas_single ~id:"kyogre" ~species:"Kyogre"
      { hp = 100; attack = 100; defense = 90; spatk = 150; spdef = 140; speed = 90 };
    ramanas_single ~id:"groudon" ~species:"Groudon"
      ~advances_after_accept:defaults.groudon_delay
      ~advances_after_chamber_confirm:defaults.groudon_chamber_delay
      { hp = 100; attack = 150; defense = 140; spatk = 100; spdef = 90; speed = 90 };
    ramanas_single ~id:"rayquaza" ~species:"Rayquaza"
      { hp = 105; attack = 150; defense = 90; spatk = 150; spdef = 90; speed = 95 };
    ramanas_hidden ~id:"ho-oh" ~species:"Ho-Oh"
      { hp = 106; attack = 130; defense = 90; spatk = 110; spdef = 154; speed = 90 };
    ramanas_hidden ~id:"lugia" ~species:"Lugia"
      { hp = 106; attack = 90; defense = 130; spatk = 90; spdef = 154; speed = 110 };
    ramanas_hidden ~id:"mewtwo" ~species:"Mewtwo"
      { hp = 106; attack = 110; defense = 90; spatk = 154; spdef = 90; speed = 130 };
    ramanas_hidden ~id:"regirock" ~species:"Regirock"
      { hp = 80; attack = 100; defense = 200; spatk = 50; spdef = 100; speed = 50 };
    ramanas_hidden ~id:"regice" ~species:"Regice"
      { hp = 80; attack = 50; defense = 100; spatk = 100; spdef = 200; speed = 50 };
    ramanas_hidden ~id:"registeel" ~species:"Registeel"
      { hp = 80; attack = 75; defense = 150; spatk = 75; spdef = 150; speed = 50 };
    ramanas_hidden ~id:"articuno" ~species:"Articuno"
      { hp = 90; attack = 85; defense = 100; spatk = 95; spdef = 125; speed = 85 };
    ramanas_hidden ~id:"zapdos" ~species:"Zapdos"
      { hp = 90; attack = 90; defense = 85; spatk = 125; spdef = 90; speed = 100 };
    ramanas_hidden ~id:"moltres" ~species:"Moltres"
      { hp = 90; attack = 100; defense = 90; spatk = 125; spdef = 85; speed = 90 };
    ramanas_hidden ~id:"raikou" ~species:"Raikou"
      { hp = 90; attack = 85; defense = 75; spatk = 115; spdef = 100; speed = 115 };
    ramanas_hidden ~id:"entei" ~species:"Entei"
      { hp = 115; attack = 115; defense = 85; spatk = 90; spdef = 75; speed = 100 };
    ramanas_hidden ~id:"suicune" ~species:"Suicune"
      { hp = 100; attack = 75; defense = 115; spatk = 90; spdef = 115; speed = 85 };
    ramanas_single ~id:"latios" ~species:"Latios" ~gender_ratio:defaults.always_male
      { hp = 80; attack = 90; defense = 80; spatk = 130; spdef = 110; speed = 110 };
    ramanas_single ~id:"latias" ~species:"Latias" ~gender_ratio:defaults.always_female
      { hp = 80; attack = 80; defense = 90; spatk = 110; spdef = 130; speed = 110 };
    sinnoh ~id:"dialga" ~species:"Dialga" ~level:levels.spear_pillar
      ~save_spot:spear_pillar_spot ~timeline:mt_coronet_timeline
      { hp = 100; attack = 120; defense = 120; spatk = 150; spdef = 100; speed = 90 };
    sinnoh ~id:"palkia" ~species:"Palkia" ~level:levels.spear_pillar
      ~save_spot:spear_pillar_spot ~timeline:mt_coronet_timeline
      { hp = 90; attack = 120; defense = 100; spatk = 150; spdef = 120; speed = 100 };
    sinnoh ~id:"uxie" ~species:"Uxie" ~level:levels.lake
      ~advances_after_accept:defaults.lake_delay
      ~save_spot:"Just outside Acuity Cavern" ~timeline:mt_coronet_timeline
      { hp = 75; attack = 75; defense = 130; spatk = 75; spdef = 130; speed = 95 };
    sinnoh ~id:"azelf" ~species:"Azelf" ~level:levels.lake
      ~advances_after_accept:defaults.lake_delay
      ~save_spot:"Just outside Valor Cavern" ~timeline:mt_coronet_timeline
      { hp = 75; attack = 125; defense = 70; spatk = 125; spdef = 70; speed = 115 };
    sinnoh ~id:"giratina" ~species:"Giratina" ~level:levels.ramanas
      ~save_spot:"Turnback Cave, third-pillar room, in front of the up door"
      ~timeline:turnback_timeline
      { hp = 150; attack = 100; defense = 120; spatk = 100; spdef = 120; speed = 90 };
    sinnoh ~id:"heatran" ~species:"Heatran" ~level:levels.ramanas
      ~gender_ratio:defaults.half_female
      ~save_spot:"Stark Mountain, first room (weekend, when Barry is absent)"
      ~timeline:heatran_timeline
      ~fallback:(Doorway_0pk_reidentify { npcs = defaults.heatran_doorway_npcs })
      { hp = 91; attack = 90; defense = 106; spatk = 130; spdef = 106; speed = 77 };
    sinnoh ~id:"regigigas" ~species:"Regigigas" ~level:levels.ramanas
      ~advances_after_accept:defaults.regigigas_delay
      ~save_spot:"Snowpoint Temple, staircase before the statue room"
      ~timeline:regigigas_timeline ~fallback:Reidentify_1pk
      { hp = 110; attack = 160; defense = 110; spatk = 80; spdef = 110; speed = 100 };
    sinnoh ~id:"darkrai" ~species:"Darkrai" ~level:levels.lake
      ~save_spot:"Secret base on Newmoon Island (needs a Digger Drill)"
      ~timeline:chamber_timeline ~fallback:Reidentify_1pk
      { hp = 70; attack = 90; defense = 90; spatk = 135; spdef = 90; speed = 125 };
    sinnoh ~id:"arceus" ~species:"Arceus" ~level:levels.arceus
      ~save_spot:"Mt. Coronet, inside the cave before Spear Pillar (Dialga or Palkia caught)"
      ~timeline:arceus_timeline
      { hp = 120; attack = 120; defense = 120; spatk = 120; spdef = 120; speed = 120 };
    sinnoh ~id:"rotom" ~species:"Rotom" ~level:levels.rotom ~guaranteed_ivs:0
      ~default_trigger:Direct_no_pokemon_model
      ~advances_after_accept:defaults.rotom_delay
      ~save_spot:"Old Chateau TV room (at night)" ~timeline:direct_timeline
      { hp = 50; attack = 50; defense = 77; spatk = 95; spdef = 77; speed = 91 };
  ]
[@@ocamlformat "disable"]

let find id = List.find_opt (fun target -> target.id = id) all
