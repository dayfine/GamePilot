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

let ( let* ) = Option.bind

let move x y rx ry ms : Walk.stick_move =
  {
    x;
    y;
    right_stick = (rx, ry);
    hold_ms = int_of_float ms;
    jump = false;
    dash = false;
  }

let stick_move = function
  | `List [ x; y; rx; ry; ms ] -> (
      match List.filter_map number [ x; y; rx; ry; ms ] with
      | [ x; y; rx; ry; ms ] -> Some (move x y rx ry ms)
      | _ -> None)
  | _ -> None

let unfollowed name moves steered : Meadow_run.leg =
  { name; moves; steered; follow = None; keyframe = None; steer = None }

let leg j : Meadow_run.leg option =
  match (text "id" j, Option.map (items "timed_sticks") (field "args" j)) with
  | Some name, Some (_ :: _ as rows) ->
      let steered =
        Option.bind (field "args" j) (field "dodge_pokemon") = Some (`Bool true)
      in
      Some (unfollowed name (List.filter_map stick_move rows) steered)
  | _ -> None

let legs_of_json j =
  match field "checkpoint" j with
  | Some c -> List.filter_map leg (items "events" c)
  | None -> []

type scene = { name : string; note : string; things : unit -> World.thing list }

let kind_of = function
  | "herd" -> Some World.Herd
  | "pale" -> Some World.Pale
  | "companion" -> Some World.Companion
  | "item" -> Some World.Item
  | _ -> None

let num_or name ~default j =
  Option.value ~default (Option.bind (field name j) number)

(* A thing's own "notice" overrides the file's; [charge] is the run's. *)
let notice ~(base : World.notice) j : World.notice =
  {
    range = num_or "range" ~default:base.range j;
    half_cone = num_or "half_cone" ~default:base.half_cone j;
    around = num_or "around" ~default:base.around j;
    charge_speed = base.charge_speed;
    charge_ms = num_or "charge_ms" ~default:base.charge_ms j;
  }

let num name j = num_or name ~default:0. j

let walk w : World.motion =
  Walk
    {
      heading = num "heading" w;
      speed = num "speed" w;
      wakes_within = num "wakes_within" w;
    }

let motion j : World.motion =
  match (field "follow" j, field "walk" j) with
  | Some f, _ -> Follow { ahead = num "ahead" f; side = num "side" f }
  | None, Some w -> walk w
  | None, None -> Stand

let curious j : World.curious =
  {
    within = num "within" j;
    ask_ms = num "ask_ms" j;
    home_speed = num "speed" j;
    home_ms = num "home_ms" j;
  }

let thing ~base j =
  let* name = text "name" j in
  let* kind = Option.bind (text "kind" j) kind_of in
  let* at = Option.bind (field "at" j) point in
  let notice = Option.map (notice ~base) (field "notice" j) in
  let curious = Option.map curious (field "curious" j) in
  Some
    (fun () ->
      World.thing name kind at ?notice ?curious
        ?unseen_beyond:(Option.bind (field "unseen_beyond" j) number)
        ~facing:(num_or "facing" ~default:0. j)
        ~motion:(motion j))

let scene ~groups j =
  let* name = text "name" j in
  let makers =
    List.concat_map
      (function
        | `String g -> Option.value ~default:[] (List.assoc_opt g groups)
        | _ -> [])
      (items "groups" j)
  in
  Some
    {
      name;
      note = Option.value ~default:"" (text "note" j);
      things = (fun () -> List.map (fun make -> make ()) makers);
    }

let scenes_of_json ?charge_ms ~charge j =
  let n = Option.value ~default:(`Assoc []) (field "notice" j) in
  let base =
    notice
      ~base:
        {
          range = 0.;
          half_cone = 0.;
          around = 0.;
          charge_speed = charge;
          charge_ms = 0.;
        }
      n
  in
  let base =
    match charge_ms with
    | Some ms -> { base with charge_ms = ms }
    | None -> base
  in
  let group (g, l) =
    (g, match l with `List l -> List.filter_map (thing ~base) l | _ -> [])
  in
  let groups =
    match field "groups" j with
    | Some (`Assoc gs) -> List.map group gs
    | _ -> []
  in
  List.filter_map (scene ~groups) (items "scenes" j)
