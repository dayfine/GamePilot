module L = Frlg_rng.Unown_letter
module P = Wild_rng_plan

let ( let* ) = Result.bind
let species = "unown"
let key = "letter"

let declared : Run_options.declared =
  {
    key;
    value = One_of (List.map L.to_string L.all);
    presence = Optional;
    doc =
      "the letter an Unown hunt aims for; refused at the start when the \
       chamber does not have it (default: any letter of the chamber)";
  }

let given l = Printf.sprintf "--options %s=%s" key (L.to_string l)

let wanted options =
  match Run_options.find options key with
  | None -> Ok None
  | Some s ->
      L.of_string s
      |> Option.to_result
           ~none:(Printf.sprintf "--options %s: %s is no Unown letter" key s)
      |> Result.map Option.some

let hunts (plan : P.t) = plan.capture.target = Species species

let aim_at letter (plan : P.t) =
  let* slots = P.slots plan in
  let letters = L.of_slots slots in
  if List.mem letter letters then Ok { plan with species = L.species letter }
  else
    Error
      (Printf.sprintf "%s: %s has no Unown %s, only %s" (given letter)
         plan.location (L.to_text letter)
         (String.concat ", " (List.map L.to_text letters)))

let aimed ~options plan =
  let* letter = wanted options in
  match letter with
  | Some l when hunts plan -> aim_at l plan
  | Some _ | None -> Ok plan

(* The trainer's ids do not change a chamber's letters: any will do. *)
let any_ids : P.trainer_ids = { tid = Some 0; sid = Some 0 }
let is_unown args = Json_field.find "species" args = Some (`String species)

let check_hunt ~options args =
  let* plan =
    P.decode ~options ~fallback:any_ids args
    |> Result.map_error (fun (c : Pokemon_engine.Failure.cause) -> c.detail)
  in
  if Non_shiny_rng.is_shiny options then Result.map ignore (aimed ~options plan)
  else
    Error
      (Printf.sprintf "--options %s needs the RNG hunt: drop shiny=false" key)

let hunt_of (e : Pokemon_engine.Plan.event) =
  match (e.kind, e.way) with
  | Named_action args, Some "wild_rng" when is_unown args -> Some args
  | _ -> None

let hunts_of (plan : Pokemon_engine.Plan.t) =
  Pokemon_engine.Plan.flatten_events plan.checkpoint.events
  |> List.filter_map hunt_of

let check_hunts ~log ~options letter = function
  | [] ->
      log (given letter ^ ": no Unown hunt in this range, so it does nothing.");
      Ok ()
  | hunts ->
      List.fold_left
        (fun acc args -> Result.bind acc (fun () -> check_hunt ~options args))
        (Ok ()) hunts

let check_plans ~log ~options plans =
  let* letter = wanted options in
  match letter with
  | None -> Ok ()
  | Some letter ->
      let* plans = plans () in
      check_hunts ~log ~options letter (List.concat_map hunts_of plans)
