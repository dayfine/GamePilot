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
