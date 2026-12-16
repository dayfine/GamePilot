module F = Json_field
module G = Sv_rules.Keyframe_gate

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* Two readings in a row stop a walk: none of 27 Area Zero runs read the rock
   spot's gate twice in a row anywhere else. *)
let walk_frames = 2

let num = function
  | `Int i -> Some (float_of_int i)
  | `Float f when Float.is_finite f -> Some f
  | _ -> None

let window ~where key obj =
  match F.find key obj with
  | None -> Ok None
  | Some (`List [ a; b ]) -> (
      match (num a, num b) with
      | Some low, Some high when low <= high -> Ok (Some { G.low; high })
      | _ -> F.error "%s%s must be [low, high] numbers, low <= high." where key)
  | Some _ -> F.error "%s%s must be [low, high] numbers, low <= high." where key

let reference_fields = [ "image"; "min_inliers"; "scale"; "yaw_deg" ]

let reference ~where obj : (G.reference, string) result =
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where reference_fields obj
  in
  let* image = F.string ~where "image" obj in
  let* min_inliers = F.int ~where "min_inliers" obj in
  let* scale = window ~where "scale" obj in
  let+ yaw_deg = window ~where "yaw_deg" obj in
  { G.image; min_inliers; scale; yaw_deg }

let gate ~where ~default_frames obj =
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where
      [ "references"; "frames" ] obj
  in
  let* references = F.records ~where "references" obj reference in
  let* frames =
    if F.has "frames" obj then F.int ~where "frames" obj else Ok default_frames
  in
  match G.check { references; frames } with
  | Ok gate -> Ok gate
  | Error detail -> F.error "%s%s." where detail

let pose ~where args =
  let+ gate = gate ~where ~default_frames:1 args in
  Sv_rules.Action.Move (Keyframe_pose { gate })

let walk_keyframe ~where args ~(wild : Sv_rules.Walk_args.wild) path =
  let* word = F.string_opt ~where "end" args in
  let* obj = F.object_opt ~where "keyframe" args in
  match (word, obj, path, wild) with
  | Some "keyframe", Some obj, Sv_rules.Walk_args.Timed_sticks _, Flee_and_go ->
      let+ g =
        gate ~where:(where ^ "keyframe.") ~default_frames:walk_frames obj
      in
      Some g
  | Some "keyframe", None, _, _ ->
      F.error "%s\"end\": \"keyframe\" needs a \"keyframe\" object." where
  | Some "keyframe", Some _, _, _ ->
      F.error
        "%s\"end\": \"keyframe\" needs \"timed_sticks\" and \"wild\": \
         \"flee_and_go\"."
        where
  | _, Some _, _, _ ->
      F.error "%s\"keyframe\" belongs with \"end\": \"keyframe\"." where
  | _, None, _, _ -> Ok None

module S = Sv_rules.Keyframe_steer

let number ~where key obj =
  match F.find key obj with
  | Some v -> (
      match num v with
      | Some f -> Ok f
      | None -> F.error "%s%s must be a number." where key)
  | None -> F.error "%s%s is missing." where key

let pair ~where key obj =
  match F.find key obj with
  | Some (`List [ a; b ]) -> (
      match (num a, num b) with
      | Some a, Some b -> Ok (a, b)
      | _ -> F.error "%s%s must be [at from_ms, at until_ms] numbers." where key
      )
  | _ -> F.error "%s%s must be [at from_ms, at until_ms] numbers." where key

let waypoint_fields =
  [
    "image";
    "min_inliers";
    "scale";
    "from_ms";
    "until_ms";
    "heading_deg";
    "tolerance_deg";
    "hold_until_next";
  ]

let waypoint ~where obj : (S.waypoint, string) result =
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where waypoint_fields obj
  in
  let* image = F.string ~where "image" obj in
  let* min_inliers = F.int ~where "min_inliers" obj in
  let* scale = window ~where "scale" obj in
  let* from_ms = F.int ~where "from_ms" obj in
  let* until_ms = F.int ~where "until_ms" obj in
  let* heading_deg = pair ~where "heading_deg" obj in
  let* tolerance_deg = number ~where "tolerance_deg" obj in
  let+ hold_until_next =
    F.bool_or ~where ~default:false "hold_until_next" obj
  in
  {
    S.image;
    min_inliers;
    scale;
    from_ms;
    until_ms;
    heading_deg;
    tolerance_deg;
    hold_until_next;
  }

let steer ~where obj =
  let* () =
    Engine_plan_format.Plan_fields.known_fields_only ~where
      [ "waypoints"; "reaim" ] obj
  in
  let* waypoints = F.records ~where "waypoints" obj waypoint in
  let* reaim = F.bool_or ~where ~default:true "reaim" obj in
  match S.check { waypoints; reaim } with
  | Ok t -> Ok t
  | Error detail -> F.error "%s%s." where detail

(* The probe matches 8 pictures at most (Keyframe_gate.check). *)
let probe_limit = 8

let gate_size = function
  | Some (g : G.t) -> List.length g.references
  | None -> 0

let walk_steer ~where args ~(wild : Sv_rules.Walk_args.wild) path ~gate =
  let* obj = F.object_opt ~where "keyframe_steer" args in
  match (obj, path, wild) with
  | None, _, _ -> Ok None
  | Some obj, Sv_rules.Walk_args.Timed_sticks _, Flee_and_go ->
      let* t = steer ~where:(where ^ "keyframe_steer.") obj in
      if gate_size gate + List.length t.waypoints > probe_limit then
        F.error
          "%sthe key-frame end and keyframe_steer match 8 pictures at most."
          where
      else Ok (Some t)
  | Some _, _, _ ->
      F.error
        "%s\"keyframe_steer\" needs \"timed_sticks\" and \"wild\": \
         \"flee_and_go\"."
        where

let walk ~where args ~wild path =
  let* gate = walk_keyframe ~where args ~wild path in
  let+ steer = walk_steer ~where args ~wild path ~gate in
  (gate, steer)
