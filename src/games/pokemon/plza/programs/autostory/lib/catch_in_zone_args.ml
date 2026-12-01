module F = Json_field
module Route = Engine_plan_format.Waypoint_route_decode

let ( let* ) = F.( let* )
let keys = [ "fourth_species"; "fifth_species" ]

let walked ~where (r : Route.t) =
  match r.by with
  | Walk -> Ok r.waypoints
  | Run | Ride | Ride_dash | Glide | Fly ->
      F.error "%sby must be \"walk\": PLZA walks a map route by walk alone."
        where

let route key args =
  let where = key ^ "." in
  let* fields = F.object_opt ~where:"" key args in
  F.map_option
    (fun fields ->
      let* r = Route.route ~where fields in
      walked ~where r)
    fields

let unknown args =
  match List.find_opt (fun (k, _) -> not (List.mem k keys)) args with
  | None -> Ok ()
  | Some (k, _) ->
      F.error "%s is not an arg of this action (fourth_species, fifth_species)"
        k

let of_args args : (Plza_story.Zone_catch.routes, string) result =
  let* () = unknown args in
  let* fourth_species = route "fourth_species" args in
  let* fifth_species = route "fifth_species" args in
  Ok { Plza_story.Zone_catch.fourth_species; fifth_species }
