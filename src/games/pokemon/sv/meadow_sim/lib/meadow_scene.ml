module World = Meadow_world
module Walk = Sv_rules.Walk_args

type plane = {
  hazards : World.hazard list;
  waypoints : (string * World.vec) list;
}

let number = function
  | `Float f -> Some f
  | `Int i -> Some (float_of_int i)
  | _ -> None

let field name = function `Assoc l -> List.assoc_opt name l | _ -> None

let text name j =
  match field name j with Some (`String s) -> Some s | _ -> None

let items name j = match field name j with Some (`List l) -> l | _ -> []

let point = function
  | `List [ x; y ] -> (
      match (number x, number y) with
      | Some x, Some y -> Some ({ x; y } : World.vec)
      | _ -> None)
  | _ -> None

let hazard_kind = function
  | "rock" -> Some World.Rock
  | "drop" -> Some World.Drop
  | "wall" -> Some World.Wall
  | _ -> None

let hazard j : World.hazard option =
  match (text "id" j, Option.bind (text "kind" j) hazard_kind) with
  | Some id, Some what ->
      Some { id; what; points = List.filter_map point (items "points" j) }
  | _ -> None

let waypoint j =
  match
    ( text "id" j,
      Option.bind (field "x" j) number,
      Option.bind (field "y" j) number )
  with
  | Some id, Some x, Some y -> Some (id, ({ x; y } : World.vec))
  | _ -> None

let plane_of_json j =
  {
    hazards = List.filter_map hazard (items "hazards" j);
    waypoints = List.filter_map waypoint (items "waypoints" j);
  }

let stick_move = function
  | `List [ x; y; rx; ry; ms ] -> (
      match (number x, number y, number rx, number ry, number ms) with
      | Some x, Some y, Some rx, Some ry, Some ms ->
          Some
            ({
               x;
               y;
               right_stick = (rx, ry);
               hold_ms = int_of_float ms;
               jump = false;
               dash = false;
             }
              : Walk.stick_move)
      | _ -> None)
  | _ -> None

let leg j : Meadow_run.leg option =
  match (text "id" j, Option.map (items "timed_sticks") (field "args" j)) with
  | Some name, Some (_ :: _ as rows) ->
      Some { name; moves = List.filter_map stick_move rows }
  | _ -> None

let legs_of_json j =
  match field "checkpoint" j with
  | Some c -> List.filter_map leg (items "events" c)
  | None -> []

(* What stands in the meadow in a scene. Places are the plane's, in seconds of
   running from Station 1's door. *)
type scene = { name : string; note : string; things : unit -> World.thing list }

let v x y : World.vec = { x; y }

let friends () =
  [
    World.thing "friend-left" Companion (v (-1.0) 1.2)
      ~motion:(Follow { ahead = 1.2; side = -1.0 });
    World.thing "friend-right" Companion (v 1.6 1.6)
      ~motion:(Follow { ahead = 1.6; side = 1.6 });
  ]

let flyer () = [ World.thing "flyer-slab-end" Pale (v (-5.6) 12.9) ]

(* A Girafarig that has noticed the player: in the hand drive three showed
   their "!" 1.3 to 2.8 s away and were passed 0.6 to 1.3 s to the side one to
   two seconds later with no battle, so the run at the player starts after the
   mark and is no faster than the player. [charge] is that speed, of the
   player's. *)
let notice ~charge : World.notice =
  { range = 2.5; half_cone = 70.; charge_speed = charge; charge_ms = 3000. }

let walker ~charge () =
  [
    World.thing "girafarig-parallel" Herd (v (-9.9) 14.3)
      ~motion:(Walk { heading = -44.; speed = 0.95; wakes_within = 1.3 })
      ~notice:{ (notice ~charge) with range = 0.9; half_cone = 180. };
  ]

(* Run c: one stands dead ahead on the last leg, under the big tree, and a
   second to the right of the line. *)
let ahead ~charge () =
  [
    World.thing "girafarig-dead-ahead" Herd (v (-15.6) 20.5) ~facing:130.
      ~notice:(notice ~charge);
    World.thing "girafarig-right" Herd (v (-13.2) 21.6) ~facing:200.
      ~notice:(notice ~charge);
  ]

let herd ~charge () =
  let notice = notice ~charge in
  [
    World.thing "girafarig-on-line" Herd (v (-14.2) 19.2) ~facing:140. ~notice;
    World.thing "girafarig-left" Herd (v (-15.8) 19.4) ~facing:200. ~notice;
    World.thing "girafarig-right" Herd (v (-12.4) 19.6) ~facing:60. ~notice;
  ]

let item () = [ World.thing "item" Item (v (-14.3) 21.2) ]

let scenes ~charge =
  let walker = walker ~charge
  and herd = herd ~charge
  and ahead = ahead ~charge in
  [
    { name = "empty"; note = "legs and rocks only"; things = (fun () -> []) };
    {
      name = "friends";
      note = "two friends alongside (run 1)";
      things = friends;
    };
    {
      name = "flyer";
      note = "pale flyer at the slab's low end (run 99.31)";
      things = flyer;
    };
    {
      name = "ahead";
      note = "Girafarig dead ahead on the last leg (run c)";
      things = ahead;
    };
    {
      name = "walker";
      note = "Girafarig walking beside the last leg";
      things = walker;
    };
    {
      name = "herd";
      note = "three Girafarig across the last leg";
      things = herd;
    };
    {
      name = "all";
      note = "friends, flyer, walker, herd, item";
      things = (fun () -> friends () @ flyer () @ walker () @ herd () @ item ());
    };
    {
      name = "no-flyer";
      note = "friends, walker, herd, item";
      things = (fun () -> friends () @ walker () @ herd () @ item ());
    };
  ]
