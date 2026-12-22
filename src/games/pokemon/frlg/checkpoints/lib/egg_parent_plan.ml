(* frlg.egg_rng's plans written for Blastoise's Squirtle (candied to
   Wartortle) and a Ditto that travels in the party, rewritten for the run's
   parent, egg, stored stage and Ditto. Events say what they stand for with
   "egg_role" in their args. GamePilot's own. *)

module T = Frlg_actions.Egg_targets
module L = Frlg_actions.Living_dex_plan

type choice = {
  parent : string;
  egg : string;
  stored : string;
  ditto : [ `Party | `Daycare | `Back ];
  parent_slot : L.slot option;
}

let ( let* ) = Result.bind

let plan_choice =
  {
    parent = "blastoise";
    egg = "squirtle";
    stored = "wartortle";
    ditto = `Party;
    parent_slot = None;
  }

let second_row = 2

let ditto_of = function
  | None | Some "party" -> Ok `Party
  | Some "daycare" -> Ok `Daycare
  | Some "back" -> Ok `Back
  | Some other ->
      Error (Printf.sprintf "ditto is %s, not party, daycare or back" other)

(* Boxes 13-14 are kept for ACE ([L.reserved_boxes]). *)
let last_box = 12
let last_pos = 29

let slot_of_text text =
  let bad =
    Error
      (Printf.sprintf "parent_slot is %s, not BOX/POS (Box 1-%d, position 0-%d)"
         text last_box last_pos)
  in
  match List.map int_of_string_opt (String.split_on_char '/' text) with
  | [ Some box; Some pos ]
    when 1 <= box && box <= last_box && 0 <= pos && pos <= last_pos ->
      Ok { L.box; pos }
  | _ -> bad

let parent_slot_of = function
  | None -> Ok None
  | Some text -> Result.map Option.some (slot_of_text text)

let target ~what name found =
  Option.to_result found
    ~none:(Printf.sprintf "%s %s has no egg_rng egg" what name)

(* The parent and its egg: the species option's row (its parent unless the
   parent option names another), else the parent option's baby. *)
let parent_and_egg find =
  match (find "species", find "parent") with
  | None, None -> Ok (plan_choice.parent, plan_choice.egg)
  | Some species, parent ->
      let* t = target ~what:"species" species (T.find species) in
      Ok (Option.value parent ~default:t.parent, species)
  | None, Some parent ->
      let* t = target ~what:"parent" parent (T.of_parent parent) in
      Ok (parent, t.species)

let stored ~egg ~plan = function
  | None -> Ok (if plan then plan_choice.stored else egg)
  | Some stage when stage = egg -> Ok egg
  | Some stage -> (
      match T.candied_stage stage with
      | Some (from, _) when from = egg -> Ok stage
      | _ -> Error (Printf.sprintf "deposit_as %s is no stage of %s" stage egg))

let choose options =
  let find = Run_options.find options in
  let* ditto = ditto_of (find "ditto") in
  let* parent_slot = parent_slot_of (find "parent_slot") in
  let* parent, egg = parent_and_egg find in
  let plan = find "species" = None && find "parent" = None in
  let* stored = stored ~egg ~plan (find "deposit_as") in
  Ok { parent; egg; stored; ditto; parent_slot }

let slugs = function
  | `String s -> Some [ s ]
  | `List l ->
      Some (List.filter_map (function `String s -> Some s | _ -> None) l)
  | _ -> None

let parent_species c names =
  List.filter_map
    (fun s ->
      if s = plan_choice.parent then Some c.parent
      else if s = "ditto" && c.ditto <> `Party then None
      else Some s)
    names

let slot_json (s : L.slot) = `Assoc [ ("box", `Int s.box); ("pos", `Int s.pos) ]

let from_slots ~slot_of species =
  let* slots =
    List.fold_right
      (fun s acc ->
        let* rest = acc in
        let* slot = slot_of s in
        Ok (slot_json slot :: rest))
      species (Ok [])
  in
  Ok (`List slots)

(* The field set in place, or added last. *)
let set key value args =
  if List.mem_assoc key args then
    List.map (fun (k, v) -> if k = key then (k, value) else (k, v)) args
  else args @ [ (key, value) ]

(* The parent put back where [parent_slot] says it was taken from. *)
let back_to_slot c args =
  match c.parent_slot with
  | Some slot when List.mem_assoc "to" args -> set "to" (slot_json slot) args
  | _ -> args

(* The parent's slot: [parent_slot], else its living-dex one. *)
let source c ~slot_of species =
  match c.parent_slot with
  | Some slot when species = c.parent -> Ok slot
  | _ -> slot_of species

(* A parent event: the plan's parent renamed, the Ditto dropped when it stays
   at the Day Care, a withdrawal's slots looked up again, a deposit's
   [parent_slot] named, and the parent taken from her second row behind a Ditto
   there first. [None]: nothing left. *)
let parent_args c ~slot_of ~action args =
  let species =
    parent_species c
      (Option.value ~default:[]
         (Option.bind (List.assoc_opt "species" args) slugs))
  in
  let was_list =
    match List.assoc_opt "species" args with
    | Some (`List _) -> true
    | _ -> false
  in
  let value =
    if was_list then `List (List.map (fun s -> `String s) species)
    else `String (String.concat "" species)
  in
  let args = set "species" value args in
  let* args =
    if List.mem_assoc "from" args then
      Result.map
        (fun f -> set "from" f args)
        (from_slots ~slot_of:(source c ~slot_of) species)
    else Ok args
  in
  let args = back_to_slot c args in
  let args =
    if action = "daycare_take" && c.ditto <> `Party then
      set "row" (`Int second_row) args
    else args
  in
  Ok (if species = [] then None else Some args)

let hatch_args c args =
  match T.candied_stage c.stored with
  | Some (_, level) when c.stored <> c.egg ->
      Some
        (set "species" (`String c.egg) args
        |> set "target_level" (`Int level)
        |> set "expect_species" (`String c.stored))
  | _ -> None

(* By ["egg_role"]: "parent" renames ["blastoise"] in ["species"] to the parent
   (the Ditto dropped unless [ditto=party]; a ["from"] gets [parent_slot] or living-dex slots; a
   [daycare_take] takes row 2 when the Ditto went in first, pret
   ShiftDaycareSlots); "ditto_back" goes with [ditto=daycare]; "hatch" candies
   the egg to the stored stage; "deposit" stores that stage. *)
let role_args c ~slot_of ~action role args =
  match role with
  | "parent" -> parent_args c ~slot_of ~action args
  | "ditto_back" -> Ok (if c.ditto = `Daycare then None else Some args)
  | "hatch" -> Ok (hatch_args c args)
  | "deposit" -> Ok (Some (set "species" (`List [ `String c.stored ]) args))
  | other ->
      Error
        (Printf.sprintf
           "egg_role %s is not parent, ditto_back, hatch or deposit" other)

let string_field key fields =
  match List.assoc_opt key fields with Some (`String s) -> Some s | _ -> None

(* An event's args and egg_role, when it has one. *)
let role_of fields =
  match List.assoc_opt "args" fields with
  | Some (`Assoc args) -> (
      match List.assoc_opt "egg_role" args with
      | Some (`String role) ->
          Ok (Some (role, List.remove_assoc "egg_role" args))
      | Some _ -> Error "egg_role is not a string"
      | None -> Ok None)
  | _ -> Ok None

let rewrite_args choice ~slot_of fields (role, args) =
  let* c = Lazy.force choice in
  let action = Option.value ~default:"" (string_field "action" fields) in
  let* rewritten = role_args c ~slot_of ~action role args in
  Ok (Option.map (fun a -> `Assoc (set "args" (`Assoc a) fields)) rewritten)

(* The choice is made at the first egg_role, so another program's options
   (a dex program's species) are never read as an egg's. *)
let event choice ~slot_of = function
  | `Assoc fields as e -> (
      let* role = role_of fields in
      match role with
      | None -> Ok (Some e)
      | Some r -> rewrite_args choice ~slot_of fields r)
  | e -> Ok (Some e)

let events choice ~slot_of l =
  List.fold_right
    (fun e acc ->
      let* rest = acc in
      let* e = event choice ~slot_of e in
      Ok (Option.fold ~none:rest ~some:(fun e -> e :: rest) e))
    l (Ok [])

let assoc_field key = function
  | `Assoc fields -> (
      match List.assoc_opt key fields with
      | Some (`Assoc f) -> Some (fields, f)
      | _ -> None)
  | _ -> None

let rewrite ~options ~slot_of json =
  let choice = lazy (choose options) in
  match assoc_field "checkpoint" json with
  | None -> Ok json
  | Some (top, cp) -> (
      match List.assoc_opt "events" cp with
      | Some (`List l) ->
          let* l = events choice ~slot_of l in
          let cp = set "events" (`List l) cp in
          Ok (`Assoc (set "checkpoint" (`Assoc cp) top))
      | _ -> Ok json)

let living_dex_slot names species =
  Option.to_result
    (L.living_dex_slot names species)
    ~none:(Printf.sprintf "%s has no living-dex slot" species)
