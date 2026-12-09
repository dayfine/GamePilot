module Route = Sv_rules.Fly_route
module F = Json_field

type t = { places : Route.place list; anchors : (Route.region * string) list }

let format = "gamepilot-sv-fly-places/2"
let asset = "src/games/pokemon/sv/fly_places/fly_places.json"
let ( let* ) = F.( let* )

let region ~where name =
  match Route.region_of_name name with
  | Some r -> Ok r
  | None ->
      F.error "%sunknown region %S (expected paldea, kitakami or blueberry)."
        where name

let number = function
  | `Int n -> Some (float_of_int n)
  | `Float f when Float.is_finite f -> Some f
  | _ -> None

let point ~where = function
  | None -> Ok None
  | Some (`List [ a; b ]) -> (
      match (number a, number b) with
      | Some x, Some y -> Ok (Some { Route.x; y })
      | _ -> F.error "%sat must be [x, y] numbers." where)
  | Some _ -> F.error "%sat must be [x, y] numbers." where

let known_fields = Engine_plan_format.Plan_fields.known_fields_only

let named_flypoint ~where name =
  Option.fold
    (Route.flypoint_of_name name)
    ~some:Result.ok
    ~none:
      (F.error "%sunknown flypoint %S (expected pokecenter or fast_travel)."
         where name)

let flypoint ~where = function
  | None -> Ok Route.Pokecenter
  | Some name -> named_flypoint ~where name

let place ~where (name, value) =
  let where = Printf.sprintf "%splaces.%s." where name in
  let* obj = F.as_object where value in
  let* () = known_fields ~where [ "region"; "at"; "flypoint"; "note" ] obj in
  let* region_name = F.string ~where "region" obj in
  let* region = region ~where region_name in
  let* at = point ~where (F.find "at" obj) in
  let* flypoint_name = F.string_opt ~where "flypoint" obj in
  let* flypoint = flypoint ~where flypoint_name in
  let* _note = F.string_opt ~where "note" obj in
  Ok { Route.name; region; at; flypoint }

let anchor ~where (name, value) =
  let where = Printf.sprintf "%sregions.%s." where name in
  let* region = region ~where name in
  let* obj = F.as_object where value in
  let* () = known_fields ~where [ "anchor" ] obj in
  let* anchor = F.string_opt ~where "anchor" obj in
  Ok (Option.map (fun a -> (region, a)) anchor)

let anchor_known ~where places (region, name) =
  let at =
    Printf.sprintf "%sregions.%s.anchor %S" where (Route.region_name region)
      name
  in
  match List.find_opt (fun (p : Route.place) -> p.name = name) places with
  | Some p when p.region = region -> Ok ()
  | Some _ -> F.error "%s is on another region." at
  | None -> F.error "%s is not a place." at

let anchors_known ~where places anchors =
  F.iter_list (anchor_known ~where places) anchors

let parse ~source json =
  let where = source ^ ": " in
  let* top = F.as_object where json in
  let* () = known_fields ~where [ "format"; "game"; "regions"; "places" ] top in
  let* written = F.string ~where "format" top in
  if written <> format then
    F.error "%sformat is %S, not %S." where written format
  else
    let* region_entries = F.entries ~where "regions" top in
    let* anchors = F.map_list (anchor ~where) region_entries in
    let anchors = List.filter_map Fun.id anchors in
    let* place_entries = F.entries ~where "places" top in
    let* places = F.map_list (place ~where) place_entries in
    let* () = anchors_known ~where places anchors in
    Ok { places; anchors }

let read () =
  Result.bind
    (Repo_io.Repo_files.read_json asset)
    (parse ~source:"fly_places.json")

let loaded = lazy (read ())
let load () = Lazy.force loaded
let places t = t.places

let find t name =
  match List.find_opt (fun (p : Route.place) -> p.name = name) t.places with
  | Some p -> Ok p
  | None ->
      Error
        (Name_suggestion.unknown ~what:"fly place" name
           (List.map (fun (p : Route.place) -> p.name) t.places))

let route t ~from ~to_ =
  let* from = find t from in
  let* to_ = find t to_ in
  let anchor =
    Option.bind (List.assoc_opt to_.region t.anchors) (fun name ->
        Result.to_option (find t name))
  in
  Route.plan ~from ~to_ ~anchor
