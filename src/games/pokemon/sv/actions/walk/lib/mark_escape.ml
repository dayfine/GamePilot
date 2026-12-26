module Mark = Sv_readers.Alert_mark

type plan = Turn of float | Run_on

type t = {
  last : (float * float) option;  (** the last picture's mark: time, bearing *)
  running : (plan * float) option;  (** and the time its mark last showed *)
}

type look = {
  mark : Mark.mark;
  marked : Overworld_camera.pokemon option;
  held : float;
  off_line : float;
  room : float -> float;
  turn : float -> after:float -> float;
}

let calm = { last = None; running = None }

(* A mark shows for about 0.7 s, and a battle may begin up to 1.5 s after it
   went. *)
let hold_ms = 1500.

(* Two pictures show one mark when they are this close in time and place. *)
let same_picture_gap_ms = 120.
let same_mark_deg = 6.

let plan t ~t_ms =
  match t.running with
  | Some (plan, seen_ms) when t_ms -. seen_ms <= hold_ms -> Some plan
  | _ -> None

let on_new_line t ~turn =
  let turned = function Turn deg -> Turn (deg +. turn) | Run_on -> Run_on in
  { t with running = Option.map (fun (p, ms) -> (turned p, ms)) t.running }

let half_turn_deg = 180.
let degrees rad = rad *. half_turn_deg /. Float.pi

(* How far right of the way run now the Pokémon is. *)
let off look =
  let at =
    match look.marked with
    | Some p -> degrees (Float.atan2 p.side p.ahead)
    | None -> Alert_escape.bearing look.mark
  in
  at -. look.held

(* Away from the Pokémon; from one dead ahead, back over the line. *)
let away_side look =
  let off = off look in
  let mark_side = if off <> 0. then off else look.off_line in
  if mark_side < 0. then 1. else -1.

let widest = Held_dodge.widest

(* The smallest turn that clears it; else the widest that puts the battle
   off. Of the turns that also pass clear of where it stands, if there are any:
   whether it runs, and how fast, is a guess. *)
let from_runner (runner : Charge.runner) ways =
  let ways =
    match List.filter (Charge.clears_standing runner) ways with
    | [] -> ways
    | clear -> clear
  in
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

let seen_before t ~t_ms at =
  match t.last with
  | Some (seen_ms, seen_at) ->
      t_ms -. seen_ms <= same_picture_gap_ms
      && Float.abs (at -. seen_at) <= same_mark_deg
  | None -> false

let next t ~t_ms look =
  match plan t ~t_ms with
  | Some (Turn deg) when off look *. deg > 0. && Float.abs (off look) < widest
    ->
      planned look
  | Some held -> held
  | None -> planned look

let noticed t ~t_ms = function
  | None -> { t with last = None }
  | Some look ->
      let at = Alert_escape.bearing look.mark in
      let running =
        if seen_before t ~t_ms at then Some (next t ~t_ms look, t_ms)
        else t.running
      in
      { last = Some (t_ms, at); running }
