module Input = Sv_actions.Story_input
module Position = Sv_readers.Minimap_position

type game_steps = {
  menu : Overworld_menu.game_steps;
  read_position : around:Position.point * float -> Position.match_result option;
}

let ( let* ) = Result.bind
let reads = 3
let view_tries = 3
let zoom = { Input.hold = 160; release = 840 }
let click = { Input.hold = 160; release = 800 }
let close_gap_ms = 2000
let log steps line = steps.menu.log ("SV map check: " ^ line)

(* The fixed view, clicked to from the rotating one. *)
let rec fixed_view steps ~tries =
  let m = steps.menu in
  match (m.read_screen ()).map with
  | Fixed -> Ok ()
  | _ when tries <= 0 ->
      Error (m.failed "map_failed" "the map did not show its fixed view.")
  | Rotating ->
      log steps "rotating view: right stick click.";
      Input.press_with click m.submit Wire.RStick;
      fixed_view steps ~tries:(tries - 1)
  | Tutorial | Not_shown ->
      Input.wait m.submit Input.poll_ms;
      fixed_view steps ~tries:(tries - 1)

let score_text = function
  | None -> "none"
  | Some ({ point; score } : Position.match_result) ->
      Printf.sprintf "(%.1f, %.1f) at %.2f" point.x point.y score

let rec read_window steps ~around ~left =
  let m = steps.read_position ~around in
  log steps ("read " ^ score_text m ^ ".");
  match m with
  | Some { point; score } when score >= Sv_readers.Map_position.min_score ->
      Some point
  | _ when left <= 1 -> None
  | _ ->
      Input.wait steps.menu.submit Input.poll_ms;
      read_window steps ~around ~left:(left - 1)

let not_read steps =
  steps.menu.failed "map_position_not_read"
    (Printf.sprintf "SV map check: the map did not read in %d tries." reads)

let on_map steps ~around =
  let* () = Overworld_menu.clear_map_tutorial steps.menu in
  let* () = fixed_view steps ~tries:view_tries in
  Input.press_with zoom steps.menu.submit Wire.ZR;
  Option.to_result ~none:(not_read steps)
    (read_window steps ~around ~left:reads)

(* B closes the map; the overworld is waited for, with B again if not. *)
let close steps =
  Input.press_with click steps.menu.submit Wire.B;
  Overworld_menu.back_to_overworld steps.menu ~gap_ms:close_gap_ms

let read steps ~around =
  let* () = Overworld_menu.open_map steps.menu in
  let found = on_map steps ~around in
  let* () = close steps in
  found

let read_point steps ~around:((p : Stick_walk.Map_leg.point), radius) =
  let around : Position.point * float = ({ x = p.x; y = p.y }, radius) in
  Result.map
    (fun ({ x; y } : Position.point) : Stick_walk.Map_leg.point -> { x; y })
    (read steps ~around)
