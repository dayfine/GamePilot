open Grid_geometry

type start = { town_map : string; stand : Tile_pos.t; facing : Direction.t }

type game_steps = {
  run_plan : Yojson.Safe.t -> (unit, string) result;
  dialog_up : unit -> bool;
  read_column : unit -> int option;
  tap : Direction.t -> unit;
  log : string -> unit;
}

let ( let* ) = Result.bind

let start_of_place (p : Frlg_places.Place_table.place) =
  { town_map = p.map; stand = p.stand; facing = p.facing }

let place_name town = town ^ "_center_outside"
let desk_x = Frlg_overworld.Standard_center.direct_corner_front.x
let max_column_taps = 6

(* Tiles of the walk on the coded rooms
   (Frlg_overworld.Standard_center): the stairs on both floors, where the
   tutorial leaves the player, the east wall's last tile and the counter's
   row. *)
let stairs_side : Tile_pos.t = { x = 2; y = 6 }
let stairs_top_row = 6
let tutorial_row = 4
let east_wall_x = 13
let counter_row = 4
let into_wall_taps = 14
let back_west_taps = east_wall_x - desk_x
let north_taps = 3
let downstairs s = s.town_map ^ "_PokemonCenter_1F"
let upstairs s = s.town_map ^ "_PokemonCenter_2F"
let tile (t : Tile_pos.t) = `List [ `Int t.x; `Int t.y ]
let str v = `String v
let dir d = str (Direction.name d)

let pose map (t : Tile_pos.t) facing =
  `Assoc
    [ ("map", str map); ("tiles", `List [ tile t ]); ("facing", dir facing) ]

(* One plan event: its id, kind, and the rest of its fields. *)
let event id kind ~why ~after fields =
  `Assoc
    ((("id", str id) :: ("kind", str kind) :: fields)
    @ [ ("declared_after", after); ("why", str why) ])

let leg (d, n) = `Assoc [ ("direction", dir d); ("tiles", `Int n) ]
let legs_args legs = `Assoc [ ("legs", `List (List.map leg legs)) ]

let taps id legs ~why ~after =
  event id "legs" ~why ~after
    [ ("action", str "taps"); ("args", legs_args legs) ]

let notes =
  `Assoc [ ("phase", str "testing"); ("notes", str "frlg.link_trade") ]

let execution = `Assoc [ ("menu", str "full") ]

let checkpoint ~id ~title ~start events =
  `Assoc
    [
      ("id", str id);
      ("title", str title);
      ("start", start);
      ("events", `List events);
    ]

let plan ~id ~title ~start events =
  `Assoc
    [
      ("format", str "gamepilot-checkpoint/1");
      ("game", str "frlg");
      ("execution", execution);
      ("metadata", notes);
      ("checkpoint", checkpoint ~id ~title ~start events);
    ]

let nurse_front : Tile_pos.t = { x = 7; y = 4 }
let stairs_top : Tile_pos.t = { x = 1; y = stairs_top_row }

let enter s =
  event "enter" "game_action" ~why:"In through the door."
    ~after:(pose (downstairs s) nurse_front North)
    [ ("action", str "center_enter") ]

let to_stairs s =
  taps "to_stairs"
    [
      (South, stairs_side.y - nurse_front.y);
      (West, nurse_front.x - stairs_side.x);
    ]
    ~why:"Beside the stairs (1, 6)."
    ~after:(pose (downstairs s) stairs_side West)

let up_stairs s =
  event "up_stairs" "step" ~why:"Onto the stairs, up to 2F."
    ~after:(pose (upstairs s) stairs_top West)
    [ ("args", `Assoc [ ("direction", dir West) ]) ]

let entry_plan s =
  plan ~id:"link-trade-entry" ~title:"In and up the stairs"
    ~start:(pose s.town_map s.stand s.facing)
    [ enter s; to_stairs s; up_stairs s ]

let tutorial_why =
  "First visit only: the Wireless Club attendant walks the player up two tiles \
   and explains the club (CableClub_EventScript_Tutorial)."

let tutorial_plan s =
  let after = pose (upstairs s) { x = 1; y = tutorial_row } North in
  plan ~id:"link-trade-tutorial" ~title:"The first visit's tutorial"
    ~start:(pose (upstairs s) stairs_top West)
    [ event "first_visit_tutorial" "scene" ~why:tutorial_why ~after [] ]

let approach_events s ~row =
  let on x y facing = pose (upstairs s) { x; y } facing in
  [
    taps "to_east_wall"
      [ (East, into_wall_taps) ]
      ~why:"East until the wall stops the player (x = 13 on console)."
      ~after:(on east_wall_x row East);
    taps "back_west"
      [ (West, back_west_taps) ]
      ~why:"Back west to the Direct Corner attendant's column."
      ~after:(on desk_x row West);
    taps "into_counter"
      [ (North, north_taps) ]
      ~why:"North into the counter, which stops the player on row 4."
      ~after:(on desk_x counter_row North);
  ]

let approach_plan s ~row =
  let facing = if row = tutorial_row then Direction.North else West in
  plan ~id:"link-trade-approach" ~title:"To the Direct Corner"
    ~start:(pose (upstairs s) { x = 1; y = row } facing)
    (approach_events s ~row)

(* Taps toward desk_x until the column reads it, then one north to face the
   attendant (the counter stops a step). *)
let rec to_desk_column steps taps_left =
  match steps.read_column () with
  | Some x when x = desk_x ->
      steps.tap Direction.North;
      Ok ()
  | Some x when taps_left > 0 ->
      steps.log (Printf.sprintf "[Desk] column %d, tapping toward %d" x desk_x);
      steps.tap (if x < desk_x then Direction.East else Direction.West);
      to_desk_column steps (taps_left - 1)
  | Some x ->
      Error
        (Printf.sprintf "desk column: at x = %d after %d taps" x max_column_taps)
  | None -> Error "desk column: the 2F room's right edge does not read"

let settle steps =
  steps.tap Direction.North;
  to_desk_column steps max_column_taps

let walk steps s =
  let* () = steps.run_plan (entry_plan s) in
  let row = if steps.dialog_up () then tutorial_row else stairs_top_row in
  let* () =
    if row = tutorial_row then (
      steps.log "[Desk] first visit: the tutorial";
      steps.run_plan (tutorial_plan s))
    else Ok ()
  in
  let* () = steps.run_plan (approach_plan s ~row) in
  to_desk_column steps max_column_taps
