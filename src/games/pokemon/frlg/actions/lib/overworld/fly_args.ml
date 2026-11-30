(* A ["fly"] game action's args. *)

type user = { slot : int; menu_row : int }
type request = { town : Fly_towns.town; user : user option }

let default_fly_row = 2
let where = "fly: "

let menu_row args =
  match Json_field.find "menu_row" args with
  | Some (`Int row) -> row
  | _ -> default_fly_row

let user args =
  match Json_field.find "slot" args with
  | Some _ ->
      Result.map
        (fun slot -> Some { slot; menu_row = menu_row args })
        (Json_field.int ~where "slot" args)
  | None -> Ok None

let town_named name =
  Result.bind (Fly_towns.load ()) (fun towns ->
      Option.to_result
        ~none:(name ^ " is no Fly destination")
        (Fly_towns.find towns name))

(* The user is any member whose menu lists FLY: a plan names none. *)
let no_species args =
  if Json_field.has "species" args then
    Json_field.error
      "%sspecies: a Fly uses the first member whose menu lists FLY; give a \
       slot to pick one."
      where
  else Ok ()

(* The user is read before the town, as the decoder that raised read them. *)
let decode args =
  let ( let* ) = Json_field.( let* ) in
  let* () = no_species args in
  let* user = user args in
  let* name = Json_field.string ~where "town" args in
  Result.map (fun town -> { town; user }) (town_named name)

let plan request (user : user) =
  { Fly.town = request.town; slot = user.slot; menu_row = user.menu_row }
