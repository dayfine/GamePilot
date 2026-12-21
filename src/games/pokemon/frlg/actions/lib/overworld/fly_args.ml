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

type game_steps = {
  read_party_moves :
    unit -> (Room_policy.member list, Pokemon_engine.Failure.cause) result;
}

(* The party read names moves by lowercase id ("fly"), as its log line
   prints them; any case is taken. *)
let fly_move = "fly"

let no_member_knows =
  Pokemon_engine.Failure.cause ~repeats:true "fly_slot_unset"
    "no party member knows Fly (moves read once, no fly_slot option and no \
     plan slot): teach one Fly or pass --options fly_slot=N"

let knows_fly (m : Room_policy.member) =
  let is_fly move = String.lowercase_ascii move = fly_move in
  Option.fold ~none:false ~some:(List.exists is_fly) m.moves

let party_slot steps =
  Result.bind (steps.read_party_moves ()) (fun members ->
      match List.find_opt knows_fly members with
      | Some m -> Ok m.slot
      | None -> Error no_member_knows)

let run_slot steps options =
  match Run_options.int options option_key with
  | Some slot -> Ok slot
  | None -> party_slot steps

let slot steps options request =
  match request.slot with
  | Some slot -> Ok slot
  | None -> run_slot steps options

let plan request ~slot = { Fly.town = request.town; slot; from_cell = None }
