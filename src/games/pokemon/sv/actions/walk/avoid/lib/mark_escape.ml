module Path = Sv_motion.Recorded_path

type plan = Turn of float | Run_on

type held = {
  plan : plan;  (** its turn plus {!Sv_motion.Walk_pose.restarted} then *)
  side : float;  (** the side away from the Pokémon then: 1 right, -1 left *)
  seen_ms : float;  (** when its mark last showed *)
}

type t = held option

type look = {
  bearing : float;
  marked : Overworld_camera.pokemon option;
  held : float;
  off_line : float;
  room : Held_dodge.room;
  turn : float -> after:float -> float;
}

let calm = None

(* A mark shows for about 0.7 s, and a battle may begin up to 1.5 s after it
   went. *)
let hold_ms = 1500.
let turned_by by = function Turn deg -> Turn (deg +. by) | Run_on -> Run_on

let plan t ~restarted ~t_ms =
  match t with
  | Some { plan; seen_ms; _ } when t_ms -. seen_ms <= hold_ms ->
      Some (turned_by (-.restarted) plan)
  | _ -> None

let turning t ~t_ms =
  match plan t ~restarted:0. ~t_ms with
  | Some (Turn _) -> true
  | Some Run_on | None -> false

(* How far right of the way run now the Pokémon is. *)
let off look =
  let at =
    match look.marked with
    | Some p -> Path.bearing (0., 0.) (p.ahead, p.side)
    | None -> look.bearing
  in
  Path.wrap (at -. look.held)

(* Away from the Pokémon; from one dead ahead, back over the line. *)
let away_side look =
  let off = off look in
  let mark_side = if off <> 0. then off else look.off_line in
  if mark_side < 0. then 1. else -1.

let widest = Held_dodge.widest

(* The smallest turn that clears it; else the widest that puts the battle
   off. *)
let from_runner (runner : Charge.runner) ways =
  match List.find_opt (Charge.clears runner) ways with
  | Some deg -> Some deg
  | None ->
      let run_on = Charge.contact_s runner runner.held in
      let later deg = Charge.contact_s runner deg > run_on in
      List.find_opt later (List.rev ways)

(* The smallest turn that clears it and everything else. Where it stands is not
   known when the reader misses it: then the widest turn, which keeps clear from
   the most places. *)
let planned look =
  let away = List.map (Float.mul (away_side look)) Held_dodge.sizes in
  let open_ways = List.filter (fun deg -> look.room deg >= 0.) away in
  let chosen =
    match look.marked with
    | Some from ->
        from_runner { from; held = look.held; turn = look.turn } open_ways
    | None -> List.find_opt (fun deg -> Float.abs deg >= widest) open_ways
  in
  match chosen with Some deg -> Turn deg | None -> Run_on

let planned_anew ~restarted ~t_ms look =
  {
    plan = turned_by restarted (planned look);
    side = away_side look;
    seen_ms = t_ms;
  }

(* On the side turned to and near the way run: not the one turned from. *)
let another held look =
  held.side *. off look > 0. && Float.abs (off look) < widest

(* One picture is enough: a mark read once is nearly always read again. *)
let noticed t ~restarted ~t_ms = function
  | None -> t
  | Some look -> (
      match (t, plan t ~restarted ~t_ms) with
      | Some held, Some (Turn _) when another held look ->
          Some (planned_anew ~restarted ~t_ms look)
      | Some held, Some _ -> Some { held with seen_ms = t_ms }
      | _ -> Some (planned_anew ~restarted ~t_ms look))
