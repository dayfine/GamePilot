(* The eggs frlg.egg_rng hatches: parent, compatibility, what else each
   needs. *)

module S = Frlg_rng.Egg_search

type t = {
  species : string;
  parent : string;
  compatibility : S.compatibility;
  note : string;
}

let own species parent note = { species; parent; compatibility = Low; note }

(* An in-game trade's Pokémon carries its own trainer ID: with our Ditto the
   Day Care man says "fairly well" (pret src/daycare.c,
   GetDaycareCompatibilityScore: 50 for different species of two trainers). *)
let traded species parent =
  { species; parent; compatibility = Medium; note = "the in-game trade's" }

(* As [traded], for a parent that came over the link cable. *)
let link_traded ?also species parent =
  let trade = "a link trade's" in
  let note =
    match also with None -> trade | Some more -> trade ^ "; " ^ more
  in
  { species; parent; compatibility = Medium; note }

let all =
  [
    own "squirtle" "blastoise" "";
    link_traded "bulbasaur" "ivysaur";
    link_traded "charmander" "charizard";
    own "pichu" "pikachu" "";
    own "cleffa" "clefairy" "";
    own "igglybuff" "jigglypuff" "";
    own "elekid" "electabuzz" "";
    own "wynaut" "wobbuffet" "Wobbuffet holds the Lax Incense (Lost Cave)";
    own "eevee" "eevee" "";
    own "omanyte" "omastar" "";
    own "tyrogue" "hitmonchan" "";
    traded "mr-mime" "mr-mime";
    traded "farfetchd" "farfetchd";
    own "togepi" "togetic" "a Togetic, from the Water Labyrinth's egg";
    traded "lickitung" "lickitung";
    traded "smoochum" "jynx";
    link_traded "magby" "magmar";
    link_traded "azurill" "marill"
      ~also:"Marill holds the Sea Incense, or the egg is a Marill";
    link_traded "kabuto" "kabutops";
  ]

let ids = List.map (fun t -> t.species) all

let species_declared : Run_options.declared =
  {
    key = "species";
    value = One_of ids;
    presence = Optional;
    doc =
      "the egg to hatch shiny, its parent left with the Ditto (default \
       squirtle, the plans')";
  }

let find species = List.find_opt (fun t -> t.species = species) all

(* The parents an egg's row does not name: Tyrogue from Hitmonlee as from
   Hitmonchan, and the other stages of a line that comes by link trade. *)
let other_parents =
  [
    ("hitmonlee", "tyrogue");
    ("bulbasaur", "bulbasaur");
    ("venusaur", "bulbasaur");
    ("charmander", "charmander");
    ("charmeleon", "charmander");
    ("azumarill", "azurill");
    ("kabuto", "kabuto");
  ]

let of_parent parent =
  match List.find_opt (fun t -> t.parent = parent) all with
  | Some t -> Some t
  | None ->
      Option.bind (List.assoc_opt parent other_parents) (fun species ->
          Option.map (fun t -> { t with parent }) (find species))

let parent_ids =
  List.sort_uniq compare
    (List.map (fun t -> t.parent) all @ List.map fst other_parents)

let parent_declared : Run_options.declared =
  {
    key = "parent";
    value = One_of parent_ids;
    presence = Optional;
    doc =
      "the Pokémon left with the Ditto, withdrawn from its living-dex slot; \
       the egg is its baby (default blastoise, a squirtle egg)";
  }

let ditto_declared : Run_options.declared =
  {
    key = "ditto";
    value = One_of [ "party"; "daycare"; "back" ];
    presence = Optional;
    doc =
      "where the Ditto is around this egg: party (the default: left after the \
       parent, taken back with it), daycare (left there before: only the \
       parent goes in and out) or back (at the Day Care, taken back to the \
       party with the parent)";
  }

(* Level evolutions an egg is candied into when its own slot is filled (pret
   pokefirered src/data/pokemon/evolution.h): the stage, the egg it comes
   from and the level. *)
let starter_level = 16
let elekid_level = 30
let tyrogue_level = 20
let fossil_level = 40
let magby_level = 30

let candied_stages =
  [
    ("wartortle", ("squirtle", starter_level));
    ("ivysaur", ("bulbasaur", starter_level));
    ("charmeleon", ("charmander", starter_level));
    ("electabuzz", ("elekid", elekid_level));
    ("hitmonlee", ("tyrogue", tyrogue_level));
    ("hitmonchan", ("tyrogue", tyrogue_level));
    ("omastar", ("omanyte", fossil_level));
    ("kabutops", ("kabuto", fossil_level));
    ("magmar", ("magby", magby_level));
  ]

let candied_stage stage = List.assoc_opt stage candied_stages

let deposit_as_declared : Run_options.declared =
  {
    key = "deposit_as";
    value = One_of (List.map fst candied_stages);
    presence = Optional;
    doc =
      "the stage the hatched shiny is candied to and stored as, when the egg's \
       own slot is filled (default: the egg itself, uncandied; with neither \
       parent nor species, wartortle as the plans)";
  }

let compatibility_of_name = function
  | "low" -> Ok S.Low
  | "medium" -> Ok S.Medium
  | "high" -> Ok S.High
  | other ->
      Error
        (Printf.sprintf "compatibility is %s, not low, medium or high" other)

let compatibility_name : S.compatibility -> string = function
  | Low -> "low"
  | Medium -> "medium"
  | High -> "high"

let describe t =
  let names = Printf.sprintf "%s + ditto, %s" t.parent in
  let base =
    Printf.sprintf "%s (%s)" t.species
      (names (compatibility_name t.compatibility))
  in
  if t.note = "" then base else base ^ "; " ^ t.note
