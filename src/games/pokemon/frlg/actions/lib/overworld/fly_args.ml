(* A ["fly"] game action's args. *)

type request = { town : Fly_towns.town; slot : int option }

let where = "fly: "
let option_key = "fly_slot"

let planned_slot args =
  match Json_field.find "slot" args with
  | Some _ -> Result.map Option.some (Json_field.int ~where "slot" args)
  | None -> Ok None

let town_named name =
  Result.bind (Fly_towns.load ()) (fun towns ->
      Option.to_result
        ~none:(name ^ " is no Fly destination")
        (Fly_towns.find towns name))

(* The slot names the member, and FLY's row is read off its menu. *)
let refused args =
  match
    List.find_opt (fun k -> Json_field.has k args) [ "species"; "menu_row" ]
  with
  | Some key ->
      Json_field.error
        "%s%s: a Fly uses the member in slot fly_slot (--options) or the \
         plan's slot, and reads FLY's row off its menu."
        where key
  | None -> Ok ()

(* The slot is read before the town, as the decoder that raised read them. *)
let decode args =
  let ( let* ) = Json_field.( let* ) in
  let* () = refused args in
  let* slot = planned_slot args in
  let* name = Json_field.string ~where "town" args in
  Result.map (fun town -> { town; slot }) (town_named name)

let unset =
  Pokemon_engine.Failure.cause ~repeats:true "fly_slot_unset"
    "no slot flies: pass --options fly_slot=N, N the party slot (from 1) of \
     the member that knows Fly"

let slot options request =
  match request.slot with
  | Some slot -> Ok slot
  | None -> Option.to_result ~none:unset (Run_options.int options option_key)

let plan request ~slot = { Fly.town = request.town; slot; from_cell = None }
