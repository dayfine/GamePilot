module F = Json_field

let leg ~where i : Yojson.Safe.t -> (Engine_rules.Stick_leg.t, string) result =
  function
  | `List [ `Int angle; `Int walk_ms ] ->
      Ok { angle_deg = float_of_int angle; walk_ms }
  | `List [ `Float angle_deg; `Int walk_ms ] -> Ok { angle_deg; walk_ms }
  | _ -> F.error "%slegs[%d] is not [angle degrees, walk ms]." where i

let legs ~where args =
  let open F in
  let* legs = field ~where "legs" args in
  match legs with
  | `List rows -> mapi_list (leg ~where) rows
  | _ -> error "%slegs is not a list of legs." where
