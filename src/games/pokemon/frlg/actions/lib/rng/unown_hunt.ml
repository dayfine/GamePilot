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

let check_event ~options (e : Pokemon_engine.Plan.event) =
  match (e.kind, e.way) with
  | Named_action args, Some "wild_rng" when is_unown args ->
      check_hunt ~options args
  | _ -> Ok ()

let check_plan ~options (plan : Pokemon_engine.Plan.t) =
  List.fold_left
    (fun acc e -> Result.bind acc (fun () -> check_event ~options e))
    (Ok ())
    (Pokemon_engine.Plan.flatten_events plan.checkpoint.events)

let check_plans ~options plans =
  let* letter = wanted options in
  if letter = None then Ok ()
  else
    let* plans = plans () in
    List.fold_left
      (fun acc p -> Result.bind acc (fun () -> check_plan ~options p))
      (Ok ()) plans
