module J = Json_field
module Route = Frlg_rng.Safari_zone_route

type t = Grass | Surf | Good_rod | Super_rod | Safari of Safari_zone_presses.t

let names = function
  | Grass -> ("grass", "grass")
  | Surf -> ("surf", "surfing")
  | Good_rod -> ("good_rod", "goodrod")
  | Super_rod -> ("super_rod", "superrod")
  | Safari r -> ("safari_" ^ Route.name r.area, "grass")

let is_fishing = function
  | Good_rod | Super_rod -> true
  | Grass | Surf | Safari _ -> false

let to_string m = fst (names m)
let table_kind m = snd (names m)

let safari_route_ms = function
  | Safari r -> Some (Safari_zone_presses.duration_ms r)
  | Grass | Surf | Good_rod | Super_rod -> None

let decode ~where args =
  Result.bind (J.string_opt ~where "method" args) (function
    | None | Some "grass" -> Ok Grass
    | Some "surf" -> Ok Surf
    | Some "good_rod" -> Ok Good_rod
    | Some "super_rod" -> Ok Super_rod
    | Some other ->
        J.error "%smethod is %s, not grass, surf, good_rod, or super_rod" where
          other)

(* A field that does not read is reported by its own reader, not here. *)
let hunt_kind args : Hunt_defaults.kind =
  let location = Result.to_option (J.string ~where:"" "location" args) in
  match decode ~where:"" args with
  | Ok m when is_fishing m -> Fishing
  | _ when Option.is_some (Option.bind location Route.of_location) -> Safari
  | _ -> Grass_or_surf

(* The fork's WildRng picks a Safari Zone target by the location; only its
   grass areas are ported. *)
let at_location ~where ~location m =
  match (Route.of_location location, m) with
  | None, m -> Ok m
  | Some area, Grass ->
      Safari_zone_presses.load area
      |> Result.map (fun r -> Safari r)
      |> Result.map_error (fun e -> where ^ e)
  | Some _, (Surf | Good_rod | Super_rod | Safari _) ->
      J.error "%sthe Safari Zone's %s target is not ported, only its grass"
        where (to_string m)

let safari_ball = "safari-ball"

(* Turns a Safari catch may take: the table's BAITs and ROCKs count as
   throws in the catch loop, at most as many as the 30 balls. *)
let safari_turns = 2 * Safari_actions.max_balls

let safari_catch ~where ~species (c : Capture_plan.t) = function
  | Safari _ when c.ball = safari_ball ->
      let policy =
        Catch_policies.spore_ball_policy ~ball_name:safari_ball
          ~max_balls:safari_turns ~max_turns:safari_turns ()
      in
      let policy =
        { policy with status_setter = None; reapply_status = false }
      in
      let safari_species = Some species in
      Ok
        (Some (policy, { Battle_catch_steps.default_config with safari_species }))
  | Safari _ ->
      J.error "%sthe Safari Zone throws %s, not %s" where safari_ball c.ball
  | (Grass | Surf | Good_rod | Super_rod) when c.ball = safari_ball ->
      J.error "%s%s is for the Safari Zone only" where safari_ball
  | Grass | Surf | Good_rod | Super_rod -> Ok None
