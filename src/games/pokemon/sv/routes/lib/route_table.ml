module F = Json_field

type place = Fly_place of string | Map_point of float * float

type point = {
  name : string;
  x : float;
  y : float;
  radius : float;
  fields : (string * Yojson.Safe.t) list;
}

type route = {
  name : string;
  map : string;
  from : place;
  to_ : place;
  avoid : (float * float * float * float) list;
  planner : string;
  points : point list;
}

type t = { routes : route list }

let format = "gamepilot-sv-routes/1"
let asset = "src/games/pokemon/sv/routes/routes.json"
let ( let* ) = F.( let* )
let known_fields = Engine_plan_format.Plan_fields.known_fields_only

let number = function
  | `Int n -> Some (float_of_int n)
  | `Float f when Float.is_finite f -> Some f
  | _ -> None

let numbers values =
  F.map_list (fun v -> Option.to_result ~none:() (number v)) values

let place ~where ~fly_places key obj =
  match F.find key obj with
  | Some (`String name) when List.mem name fly_places -> Ok (Fly_place name)
  | Some (`String name) ->
      Error
        (where ^ key ^ ": "
        ^ Name_suggestion.unknown ~what:"fly place" name fly_places)
  | Some (`List values) -> (
      match numbers values with
      | Ok [ x; y ] -> Ok (Map_point (x, y))
      | _ -> F.error "%s%s must be a fly place's name or [x, y]." where key)
  | _ -> F.error "%s%s must be a fly place's name or [x, y]." where key

let avoid_area ~where = function
  | `List values -> (
      match numbers values with
      | Ok [ x; y; rx; ry ] -> Ok (x, y, rx, ry)
      | _ -> F.error "%savoid items must be [x, y, rx, ry]." where)
  | _ -> F.error "%savoid items must be [x, y, rx, ry]." where

let point_fields ~where = function
  | [] -> Ok []
  | [ `Assoc fields ] -> Ok fields
  | _ -> F.error "%sa point's fifth item must be an object of fields." where

let point ~where i row =
  let where = F.item_where where "points" i in
  let bad () =
    F.error "%smust be [name, x, y, radius] (and an object of fields)." where
  in
  match row with
  | `List (`String name :: x :: y :: radius :: rest) -> (
      match numbers [ x; y; radius ] with
      | Ok [ x; y; radius ] when radius >= 0. ->
          let* fields = point_fields ~where rest in
          Ok { name; x; y; radius; fields }
      | _ -> bad ())
  | _ -> bad ()

let route_fields = [ "map"; "from"; "to"; "avoid"; "planner"; "note"; "points" ]

let route ~where ~fly_places (name, value) =
  let where = Printf.sprintf "%sroutes.%s." where name in
  let* obj = F.as_object where value in
  let* () = known_fields ~where route_fields obj in
  let* map = F.string ~where "map" obj in
  let* from = place ~where ~fly_places "from" obj in
  let* to_ = place ~where ~fly_places "to" obj in
  let* avoid_items = F.list_opt ~where "avoid" obj in
  let* avoid =
    F.map_list (avoid_area ~where) (Option.value ~default:[] avoid_items)
  in
  let* planner = F.string ~where "planner" obj in
  let* _note = F.string_opt ~where "note" obj in
  let* rows = F.list_opt ~where "points" obj in
  match Option.value ~default:[] rows with
  | [] -> F.error "%spoints must list one point or more." where
  | rows ->
      let* points = F.mapi_list (point ~where) rows in
      Ok { name; map; from; to_; avoid; planner; points }

let unique_names ~where routes =
  let names = List.map (fun (r : route) -> r.name) routes in
  match
    List.find_opt
      (fun n -> List.length (List.filter (String.equal n) names) > 1)
      names
  with
  | Some n -> F.error "%sroutes names %s twice." where n
  | None -> Ok { routes }

let parse ~source ~fly_places json =
  let where = source ^ ": " in
  let* top = F.as_object where json in
  let* () = known_fields ~where [ "format"; "game"; "routes" ] top in
  let* written = F.string ~where "format" top in
  if written <> format then
    F.error "%sformat is %S, not %S." where written format
  else
    let* entries = F.entries ~where "routes" top in
    let* routes = F.map_list (route ~where ~fly_places) entries in
    unique_names ~where routes

let fly_place_names () =
  Result.map
    (fun table ->
      List.map
        (fun (p : Sv_rules.Fly_route.place) -> p.name)
        (Sv_fly_places.Fly_place_table.places table))
    (Sv_fly_places.Fly_place_table.load ())

let read () =
  let* fly_places = fly_place_names () in
  let* json = Repo_io.Repo_files.read_json asset in
  parse ~source:"routes.json" ~fly_places json

let loaded = lazy (read ())
let load () = Lazy.force loaded
let routes t = t.routes

let find t name =
  match List.find_opt (fun (r : route) -> r.name = name) t.routes with
  | Some r -> Ok r
  | None ->
      Error
        (Name_suggestion.unknown ~what:"route" name
           (List.map (fun (r : route) -> r.name) t.routes))

let number_json f =
  if Float.is_integer f then `Int (int_of_float f) else `Float f

let waypoint_json (p : point) : Yojson.Safe.t =
  `Assoc
    ([
       ("name", `String p.name);
       ("to", `List [ number_json p.x; number_json p.y ]);
       ("radius", number_json p.radius);
     ]
    @ p.fields)

let waypoints_json r = `List (List.map waypoint_json r.points)
