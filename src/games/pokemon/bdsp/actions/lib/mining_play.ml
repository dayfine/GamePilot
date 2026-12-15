open Bdsp_underground
module H = Screen_graph.Held_screen
module P = Switch.Switch_presses

let ( let* ) = Result.bind

type input_timing = { hold_ms : int; cooldown_ms : int }
type dig_cfg = { default_announced : int; frame_timeout_ms : int }

type wall_cfg = {
  appear_timeout_ms : int;
  clear_hold_ms : float;
  min_covered : int;
}

let tool_input = { hold_ms = 100; cooldown_ms = 250 }
let cursor_input = { hold_ms = 60; cooldown_ms = 80 }
let strike_input = { hold_ms = 80; cooldown_ms = 350 }
let dig = { default_announced = 3; frame_timeout_ms = 1000 }

let wall_cfg =
  { appear_timeout_ms = 8000; clear_hold_ms = 200.; min_covered = 20 }

let toggle_mining_tool () =
  P.press ~hold_ms:tool_input.hold_ms ~cooldown_ms:tool_input.cooldown_ms Wire.R

let mining_strike () =
  P.press ~hold_ms:strike_input.hold_ms ~cooldown_ms:strike_input.cooldown_ms
    Wire.A

let press_cursor btn =
  P.press ~hold_ms:cursor_input.hold_ms ~cooldown_ms:cursor_input.cooldown_ms
    btn

let repeat_cursor btn n =
  for _ = 1 to abs n do
    press_cursor btn
  done

let mining_move_cursor ~dx ~dy =
  if dx > 0 then repeat_cursor Wire.Right dx
  else if dx < 0 then repeat_cursor Wire.Left dx;
  if dy > 0 then repeat_cursor Wire.Down dy
  else if dy < 0 then repeat_cursor Wire.Up dy

let send_press = function
  | Mining_minigame.Toggle_tool -> toggle_mining_tool ()
  | Mining_minigame.Strike -> mining_strike ()
  | Mining_minigame.Move_cursor Left -> press_cursor Wire.Left
  | Mining_minigame.Move_cursor Right -> press_cursor Wire.Right
  | Mining_minigame.Move_cursor Up -> press_cursor Wire.Up
  | Mining_minigame.Move_cursor Down -> press_cursor Wire.Down

let is_covered = function Mining_wall.Covered _ -> true | _ -> false

let covered_count (obs : Mining_wall.observation) =
  Array.fold_left
    (fun acc row ->
      Array.fold_left (fun n c -> n + Bool.to_int (is_covered c)) acc row)
    0 obs.grid

let wait_wall_visible ~announced_ref () =
  let wall_ready m =
    (match Bdsp_readers.Mining_announce_reader.read m with
    | Some n -> announced_ref := Some n
    | None -> ());
    let obs =
      Bdsp_readers.Mining_grid.read_observation
        ~announced_items:dig.default_announced
        ~integrity:Mining_wall.max_integrity m
    in
    if covered_count obs >= wall_cfg.min_covered then Some () else None
  in
  match
    H.wait_for ~timeout_ms:wall_cfg.appear_timeout_ms
      (H.held wall_cfg.clear_hold_ms wall_ready)
  with
  | Some () -> Ok ()
  | None -> Error "dig_wall_smart: mining wall never appeared"

(* One frame of the mining screen, read by Bdsp_readers. *)
let look_of_frame m =
  let module G = Bdsp_readers.Mining_grid in
  {
    Mining_minigame.dialog_shown = Bdsp_readers.Dialog_detector.shown m;
    on_mining_screen = G.on_mining_screen m;
    gauge_integrity = G.crack_gauge_integrity m;
    selected_tool = G.selected_tool m;
    read_wall =
      (fun ~cursor ~prev ~announced_items ~integrity ->
        G.read_observation ~cursor ?prev ~announced_items ~integrity m);
  }

let look () =
  match Effects.await ~timeout_ms:dig.frame_timeout_ms (fun _ -> true) with
  | Effects.Timeout -> Error "dig_wall_smart: timed out waiting for frame"
  | Effects.Holds m -> Ok (look_of_frame m)

let console_game_steps ~log =
  { Mining_loop.look; act = send_press; wait = P.wait; now = Effects.now; log }

let dig_wall_smart ?announced_items ~log ~picture ~goal ~tally () =
  let module R = Bdsp_readers in
  let probes =
    R.Dialog_detector.probes ~picture
    @ R.Mining_announce_reader.probes ~picture
    @ R.Mining_grid.probes ~picture
  in
  Effects.with_probes probes (fun () ->
      let announced_ref = ref announced_items in
      let* () = wait_wall_visible ~announced_ref () in
      let announced =
        Option.value !announced_ref ~default:dig.default_announced
      in
      log (Printf.sprintf "Starting smart dig (announced_items=%d)" announced);
      let* outcome =
        Mining_loop.run ~max_steps:Mining_minigame.max_moves
          (console_game_steps ~log)
          (Mining_minigame.start ~goal ~tally ~announced_items:announced)
      in
      Ok (outcome.steps, Mining_minigame.bailed outcome.memory))

let collect_dig_yields = Dig_yields.collect
