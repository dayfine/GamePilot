module F = Json_field

let ( let* ) = F.( let* )

let number = function
  | `Int n -> Some (float_of_int n)
  | `Float f when Float.is_finite f -> Some f
  | _ -> None

(* [[a, b]] or [[a, b, radius]], the radius 0 or more. *)
let triple ~what ~default value =
  let numbers = function
    | `List [ a; b ] -> (number a, number b, Some default)
    | `List [ a; b; r ] -> (number a, number b, number r)
    | _ -> (None, None, None)
  in
  match numbers value with
  | Some a, Some b, Some r when r >= 0. -> Ok (a, b, r)
  | _ -> Error what

let number_json f =
  if Float.is_integer f then `Int (int_of_float f) else `Float f

let waypoint ~name i (x, y, radius) : Yojson.Safe.t =
  `Assoc
    [
      ("name", `String (Printf.sprintf "%s_%02d" name (i + 1)));
      ("to", `List [ number_json x; number_json y ]);
      ("radius", number_json radius);
    ]

(* Each offset's point from the one before it. *)
let points (x0, y0, r0) offsets =
  List.rev
    (List.fold_left
       (fun acc (dx, dy, r) ->
         match acc with
         | (x, y, _) :: _ -> (x +. dx, y +. dy, r) :: acc
         | [] -> [ (dx, dy, r) ])
       [ (x0, y0, r0) ]
       offsets)

let offsets ~where ~radius obj =
  let* items = F.list_opt ~where "offsets" obj in
  F.mapi_list
    (fun i item ->
      Result.map_error
        (fun what -> Printf.sprintf "%soffsets[%d] %s" where i what)
        (triple ~what:"must be [dx, dy] or [dx, dy, radius]." ~default:radius
           item))
    (Option.value ~default:[] items)

let waypoints ~where obj =
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where
      [ "name"; "radius"; "from"; "offsets" ]
      obj
  in
  let* name = F.string ~where "name" obj in
  let* radius_json = F.field ~where "radius" obj in
  let* radius =
    match number radius_json with
    | Some r when r >= 0. -> Ok r
    | _ -> F.error "%sradius must be a number of map px, 0 or more." where
  in
  let* from_json = F.field ~where "from" obj in
  let* from =
    Result.map_error
      (fun what -> where ^ "from " ^ what)
      (triple ~what:"must be [x, y] or [x, y, radius]." ~default:radius
         from_json)
  in
  let* offsets = offsets ~where ~radius obj in
  Ok (`List (List.mapi (waypoint ~name) (points from offsets)))
