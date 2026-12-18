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

let all =
  [
    own "squirtle" "blastoise" "";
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
