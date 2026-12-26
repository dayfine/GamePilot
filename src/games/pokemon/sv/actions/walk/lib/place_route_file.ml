open Json_field
module Route = Sv_rules.Goal_route

let ms_per_s = 1000.

let finite ~where = function
  | `Float f when Float.is_finite f -> Ok f
  | `Int i -> Ok (float_of_int i)
  | _ -> error "%s is not a number." where

let number ~where key fields =
  let* value = field ~where key fields in
  finite ~where:(where ^ key) value

let known_fields ~where fields known =
  iter_list
    (fun (key, _) ->
      if List.mem key known then Ok ()
      else error "%s%s is not a field." where key)
    fields

let object_at ~where key fields =
  let* value = field ~where key fields in
  let where = where ^ key ^ "." in
  let+ fields = as_object where value in
  (where, fields)

let pose ~where fields : (Sv_nav.Goal_walk.pose, string) result =
  let* where, fields = object_at ~where "from" fields in
  let* () = known_fields ~where fields [ "right"; "ahead"; "heading" ] in
  let* x = number ~where "right" fields in
  let* y = number ~where "ahead" fields in
  let+ heading = number ~where "heading" fields in
  ({ x; y; heading } : Sv_nav.Goal_walk.pose)

let place ~where json : (Route.point, string) result =
  let* fields = as_object where json in
  let* () = known_fields ~where fields [ "right"; "ahead" ] in
  let* x = number ~where "right" fields in
  let+ y = number ~where "ahead" fields in
  ({ x; y } : Route.point)

let point ~where json : (Route.point, string) result =
  match json with
  | `List [ right; ahead ] ->
      let* x = finite ~where:(where ^ "right") right in
      let+ y = finite ~where:(where ^ "ahead") ahead in
      ({ x; y } : Route.point)
  | _ -> error "%sa point is [right, ahead]." where

let items ~where key fields decode =
  let* items = list_opt ~where key fields in
  match items with
  | None -> error "%s%s is missing." where key
  | Some items ->
      mapi_list (fun i -> decode ~where:(item_where where key i)) items

let hazard ~where json : (Route.hazard, string) result =
  let* fields = as_object where json in
  let* () = known_fields ~where fields [ "id"; "kind"; "points" ] in
  let* id = string ~where "id" fields in
  let* name = string ~where "kind" fields in
  let* points = items ~where "points" fields point in
  match (Route.hazard_kind_of_name name, points) with
  | None, _ -> error "%skind is \"rock\", \"drop\" or \"wall\"." where
  | Some _, ([] | [ _ ]) -> error "%spoints are two at least." where
  | Some kind, _ -> Ok ({ id; kind; points } : Route.hazard)

let of_json ~where json : (Place_way.route, string) result =
  let* fields = as_object where json in
  let* () =
    known_fields ~where fields [ "from"; "places"; "ground"; "unplaced_s" ]
  in
  let* from = pose ~where fields in
  let* places = items ~where "places" fields place in
  let* hazards = items ~where "ground" fields hazard in
  let* unplaced_s = number ~where "unplaced_s" fields in
  if places = [] then error "%splaces names no place." where
  else
    let ground = Sv_nav.Ground_room.known hazards in
    Ok
      ({ from; places; ground; unplaced_ms = unplaced_s *. ms_per_s }
        : Place_way.route)

let read path =
  let* json = Repo_io.Json_file.read path in
  of_json ~where:(path ^ ": ") json
