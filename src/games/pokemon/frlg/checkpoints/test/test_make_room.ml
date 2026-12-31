(* Make_room: the Center nearest the save, and the generated checkpoint. *)

open Frlg_checkpoints
module R = Room_policy

let table = Result.get_ok (Frlg_actions.Fly_towns.load ())
let places = Result.get_ok (Frlg_places.Place_table.load ())

(* The maps of the world, with every standard Center's coded room. *)
let world = Result.get_ok (Checkpoint_run.load_world ())
let maps = world.maps

(* Each Center of the world: a coded room (it has the "pc_front" point no map
   file has) or its map file. *)
let world_centers () =
  List.init (Grid_maps.Connected_maps.size maps) (fun i ->
      Grid_maps.Connected_maps.map maps i)
  |> List.filter (fun (m : Grid_maps.Map_data.t) ->
         String.ends_with ~suffix:"_PokemonCenter_1F" m.name)
  |> List.partition (fun (m : Grid_maps.Map_data.t) ->
         Grid_maps.Map_data.String_map.mem "pc_front" m.points)
  |> fun (coded, mapped) ->
  Printf.sprintf "%d coded; mapped: %s" (List.length coded)
    (String.concat ", "
       (List.map (fun (m : Grid_maps.Map_data.t) -> m.name) mapped))

let nearest map () =
  match Make_room.nearest_center table ~places ~maps map with
  | Ok center -> center.town.name
  | Error e -> "error: " ^ e

let member slot species level moves : R.member =
  { slot; species; level = Some level; moves = Some moves }

(* Console B's save, the moves as a plain run would have them. *)
let console_b =
  [
    member 1 "blastoise" 59 [ "surf"; "strength" ];
    member 2 "eevee" 25 [ "tackle" ];
    member 3 "pidgey" 24 [ "fly"; "gust" ];
    member 4 "oddish" 12 [ "cut"; "absorb" ];
    member 5 "lapras" 25 [ "surf"; "sing" ];
    member 6 "magikarp" 5 [ "splash" ];
  ]

let room_of ~party ~deposits () : Make_room.room =
  let center =
    Result.get_ok (Make_room.nearest_center table ~places ~maps "ViridianCity")
  in
  { center; deposits; party; needed_moves = [ "cut"; "fly" ] }

let room () =
  room_of ~party:console_b
    ~deposits:
      [ { slot = 2; species = "eevee" }; { slot = 6; species = "magikarp" } ]
    ()

(* Two members of the same species: only the deposited slot leaves the party. *)
let duplicate_pidgey_later_deposited =
  [
    member 1 "blastoise" 59 [ "surf"; "strength" ];
    member 2 "pidgey" 24 [ "fly"; "gust" ];
    member 3 "pidgey" 5 [ "tackle" ];
    member 4 "oddish" 12 [ "cut"; "absorb" ];
    member 5 "lapras" 25 [ "surf"; "sing" ];
    member 6 "magikarp" 5 [ "splash" ];
  ]

let duplicate_pidgey_earlier_deposited =
  [
    member 1 "blastoise" 59 [ "surf"; "strength" ];
    member 2 "pidgey" 5 [ "tackle" ];
    member 3 "oddish" 12 [ "cut"; "absorb" ];
    member 4 "lapras" 25 [ "surf"; "sing" ];
    member 5 "pidgey" 24 [ "fly"; "gust" ];
    member 6 "magikarp" 5 [ "splash" ];
  ]

(* The deposit event's args: each member by the slot it was read in. *)
let deposit_args room () =
  let open Yojson.Safe.Util in
  let events =
    Make_room.room_plan (room ()) |> member "checkpoint" |> member "events"
  in
  match
    List.find_opt (fun e -> member "id" e = `String "deposit") (to_list events)
  with
  | Some e -> Yojson.Safe.to_string (member "args" e)
  | None -> "no deposit"

let plan room () =
  match
    Pokemon_engine.Plan_decode.decode ~source:"00-make-room"
      (Make_room.room_plan (room ()))
  with
  | Error e -> "error: " ^ e
  | Ok p ->
      let promised = Pokemon_engine.Postconditions.stated p.postconditions in
      String.concat "; "
        (List.map
           (fun (e : Pokemon_engine.Plan.event) ->
             e.id ^ " " ^ Option.value e.way ~default:"")
           p.checkpoint.events)
      ^ " | ends "
      ^ Option.fold ~none:"?"
          ~some:(fun (g : Pokemon_engine.Pose.grid) -> g.map)
          promised.position
      ^ " | party "
      ^ (match promised.party with
        | Some (Party_in_order l) -> String.concat ", " l
        | _ -> "?")
      ^ " | knows "
      ^ String.concat ", "
          (List.map
             (fun (k : Pokemon_engine.Postconditions.knows) ->
               k.species ^ " " ^ String.concat "+" k.moves)
             promised.knows)

let case name input expectation : Table_test.case = { name; input; expectation }

let () =
  Table_test.run "make room"
    [
      case "the world's Centers: every standard one's coded room wins"
        world_centers
        "17 coded; mapped: IndigoPlateau_PokemonCenter_1F, \
         OneIsland_PokemonCenter_1F";
      case "Pallet Town: Viridian (Pallet has no Center)" (nearest "PalletTown")
        "ViridianCity";
      case "inside Pallet: the town of the map"
        (nearest "PalletTown_PlayersHouse_1F")
        "ViridianCity";
      case "upstairs in Pallet: indoor warps reach the town"
        (nearest "PalletTown_PlayersHouse_2F")
        "ViridianCity";
      case "Indigo Plateau Center: indoor warp to Fly landing"
        (nearest "IndigoPlateau_PokemonCenter_1F")
        "PewterCity";
      case "Lavender: its own Center" (nearest "LavenderTown") "LavenderTown";
      case "Celadon: its own Center, a coded room" (nearest "CeladonCity")
        "CeladonCity";
      case "Indigo Plateau: not its own Center, which has no PC at (11, 2)"
        (nearest "IndigoPlateau") "PewterCity";
      case "One Island: never a Kanto Center, a Fly stays in its region"
        (nearest "OneIsland")
        "error: no Fly town of sevii_123 has a standard Center in the maps";
      case "a route: no Fly town" (nearest "Route16")
        "error: Route16 is in no Fly town: give a town's map";
      case "console B: each deposit by its slot as read" (deposit_args room)
        {|{"members":[{"species":"eevee","target_slot":2},{"species":"magikarp","target_slot":6}]}|};
      case "console B: the generated checkpoint" (plan room)
        "fly_to_center fly; to_pc run; deposit pc_deposit; out_of_center run | \
         ends ViridianCity | party blastoise, pidgey, oddish, lapras | knows \
         oddish cut, pidgey fly";
      case "duplicate species: depositing later slot keeps earlier flyer"
        (plan
           (room_of ~party:duplicate_pidgey_later_deposited
              ~deposits:
                [
                  { slot = 3; species = "pidgey" };
                  { slot = 6; species = "magikarp" };
                ]))
        "fly_to_center fly; to_pc run; deposit pc_deposit; out_of_center run | \
         ends ViridianCity | party blastoise, pidgey, oddish, lapras | knows \
         oddish cut, pidgey fly";
      case "duplicate species: depositing earlier slot keeps later flyer"
        (plan
           (room_of ~party:duplicate_pidgey_earlier_deposited
              ~deposits:
                [
                  { slot = 2; species = "pidgey" };
                  { slot = 6; species = "magikarp" };
                ]))
        "fly_to_center fly; to_pc run; deposit pc_deposit; out_of_center run | \
         ends ViridianCity | party blastoise, oddish, lapras, pidgey | knows \
         oddish cut, pidgey fly";
    ]
