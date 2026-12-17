module F = Json_field
module R = Sv_rules.Goal_route

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let known = Engine_plan_format.Plan_fields.known_fields_only

let num = function
  | `Int i -> Some (float_of_int i)
  | `Float f when Float.is_finite f -> Some f
  | _ -> None

let point_of ~where key = function
  | `List [ a; b ] -> (
      match (num a, num b) with
      | Some x, Some y -> Ok { R.x; y }
      | _ -> F.error "%s%s must be [x, y] numbers." where key)
  | _ -> F.error "%s%s must be [x, y] numbers." where key

let point ~where key obj =
  match F.find key obj with
  | Some v -> point_of ~where key v
  | None -> F.error "%s%s is missing." where key

let number_or ~where ~default key obj =
  match F.find key obj with
  | None -> Ok default
  | Some v -> (
      match num v with
      | Some f -> Ok f
      | None -> F.error "%s%s must be a number." where key)

let number_opt ~where key obj =
  match F.find key obj with
  | None -> Ok None
  | Some v -> (
      match num v with
      | Some f -> Ok (Some f)
      | None -> F.error "%s%s must be a number." where key)

let landmark_fields =
  [
    "id";
    "at";
    "error";
    "at_deg";
    "range_s";
    "range_sd";
    "image";
    "min_inliers";
    "scale";
  ]

let picture_fields = [ "image"; "min_inliers"; "scale" ]

let landmark ~where obj : (R.landmark, string) result =
  let* () = known ~where landmark_fields obj in
  let* id = F.string ~where "id" obj in
  let* at = point ~where "at" obj in
  let* error = number_or ~where ~default:0. "error" obj in
  let* at_deg = number_or ~where ~default:0. "at_deg" obj in
  let* range_s = number_opt ~where "range_s" obj in
  let* range_sd = number_opt ~where "range_sd" obj in
  let+ reference =
    Keyframe_decode.reference ~where
      (List.filter (fun (k, _) -> List.mem k picture_fields) obj)
  in
  { R.id; at; error; reference; at_deg; range_s; range_sd }

let approach ~where obj : (R.approach, string) result =
  let* () = known ~where [ "look"; "keyframe"; "walk_in_ms" ] obj in
  let* look = F.records ~where "look" obj Keyframe_decode.reference in
  let* gate_obj = F.field ~where "keyframe" obj in
  let* gate_obj = F.as_object (where ^ "keyframe") gate_obj in
  let* gate =
    Keyframe_decode.gate ~where:(where ^ "keyframe.") ~default_frames:2 gate_obj
  in
  let+ walk_in_ms = F.int ~where "walk_in_ms" obj in
  { R.look; gate; walk_in_ms }

let hazard_kind ~where obj =
  let* name = F.string ~where "kind" obj in
  match R.hazard_kind_of_name name with
  | Some k -> Ok k
  | None -> F.error "%skind must be \"rock\", \"drop\" or \"wall\"." where

let hazard ~where obj : (R.hazard, string) result =
  let* () = known ~where [ "id"; "kind"; "points"; "note" ] obj in
  let* id = F.string ~where "id" obj in
  let* kind = hazard_kind ~where obj in
  let+ points =
    match F.find "points" obj with
    | Some (`List items) -> F.map_list (point_of ~where "points") items
    | _ -> F.error "%spoints must be a list of [x, y] points." where
  in
  { R.id; kind; points }

let goal_fields =
  [
    "plane";
    "from";
    "from_heading";
    "via";
    "to";
    "within";
    "landmarks";
    "approach";
    "hazards";
  ]

let via ~where obj =
  match F.find "via" obj with
  | None -> Ok []
  | Some (`List items) -> F.map_list (point_of ~where "via") items
  | Some _ -> F.error "%svia must be a list of [x, y] points." where

let goal ~where obj =
  let* () = known ~where goal_fields obj in
  let* _plane = F.string_opt ~where "plane" obj in
  let* from =
    if F.has "from" obj then point ~where "from" obj
    else Ok { R.x = 0.; y = 0. }
  in
  let* from_heading = number_or ~where ~default:0. "from_heading" obj in
  let* via = via ~where obj in
  let* goal = point ~where "to" obj in
  let* within = number_or ~where ~default:1. "within" obj in
  let* landmarks = F.records ~where "landmarks" obj landmark in
  let* approach_obj = F.object_opt ~where "approach" obj in
  let* approach =
    F.map_option (approach ~where:(where ^ "approach.")) approach_obj
  in
  let* hazards = F.records ~where "hazards" obj hazard in
  match
    R.check
      { from; from_heading; via; goal; within; landmarks; approach; hazards }
  with
  | Ok g -> Ok g
  | Error detail -> F.error "%s%s." where detail

let walk_goal ~where args ~(wild : Sv_rules.Walk_args.wild) =
  let* obj = F.object_opt ~where "goal" args in
  match (obj, wild) with
  | None, _ -> Ok None
  | Some obj, Flee_and_go ->
      let+ g = goal ~where:(where ^ "goal.") obj in
      Some g
  | Some _, _ -> F.error "%s\"goal\" needs \"wild\": \"flee_and_go\"." where
