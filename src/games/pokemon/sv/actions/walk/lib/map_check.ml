(* Y opens the map, as the fork does; a rotating view is clicked fixed and ZR
   zooms in, as the fork does before a marker; B closes it, again every 2 s.
   Unlike Overworld_menu.fly, no 2.5 s watch for the tutorial: the view is read
   at once, as the fork's open_map_from_overworld returns on its first fixed
   view, and a tutorial page is turned only when it reads. The tutorial shows only the
   first time the map opens, so a watch on every check costs time for
   nothing. *)

module Input = Sv_actions.Story_input
module Position = Sv_readers.Minimap_position

type game_steps = {
  menu : Overworld_menu.game_steps;
  read_position : around:Position.point * float -> Position.match_result option;
  read_battle_menu : unit -> bool;
}

let ( let* ) = Result.bind
let reads = 3
let view_tries = 3
let zoom = { Input.hold = 160; release = 840 }
let click = { Input.hold = 160; release = 800 }
let close_gap_ms = 2000
let log steps line = steps.menu.log ("SV map check: " ^ line)

(* The fixed view, clicked to from the rotating one; a tutorial page read on
   the way is turned (Overworld_menu.clear_map_tutorial). *)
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
  | Tutorial ->
      let* () = Overworld_menu.clear_map_tutorial m in
      fixed_view steps ~tries:(tries - 1)
  | Not_shown ->
      Input.wait m.submit Input.poll_ms;
      fixed_view steps ~tries:(tries - 1)

let score_text = function
  | None -> "none"
  | Some ({ point; score } : Position.match_result) ->
      Printf.sprintf "(%.1f, %.1f) at %.3f" point.x point.y score

(* Where icons cover the map (beside a Pokecenter), the map check can read
   the right place below the reader's bar, while wrong reads score lower
   still. When no read reaches the bar, a read of [low_min_score] or more
   stands if it lies within [hint_agree_px] of the hint, where the walk
   believes the player is (the hold's dead-reckoned end). *)
let low_min_score = 0.40
let hint_agree_px = 30.0

(* Every map check: a read of [window_min_score] or more stands anywhere in
   the searched window, however far from the hint. A window that spans a
   whole leg has its hint at the leg's middle, far from a player stopped
   short. The score sits under a cave's reads of the right place, which lie
   between 0.45 and 0.55 on its plain map; the window bounds how far off a
   read this low can be. *)
let window_min_score = 0.45

let from_hint ~around:((hint : Position.point), _) (p : Position.point) =
  Float.hypot (p.x -. hint.x) (p.y -. hint.y)

let agreeing ~around = function
  | Some ({ point; score } : Position.match_result)
    when score >= low_min_score && from_hint ~around point <= hint_agree_px ->
      Some point
  | Some ({ point; score } : Position.match_result)
    when score >= window_min_score && from_hint ~around point <= snd around ->
      Some point
  | _ -> None

(* The map is a still picture: a read that repeats the one before it (within
   [repeat_px] and [repeat_score]) will not change on a third. *)
let repeat_px = 2.0
let repeat_score = 0.02

let repeats previous m =
  match (previous, m) with
  | Some (a : Position.match_result), Some (b : Position.match_result) ->
      Float.hypot (a.point.x -. b.point.x) (a.point.y -. b.point.y) <= repeat_px
      && Float.abs (a.score -. b.score) <= repeat_score
  | _ -> false

(* The first read that stands ends the check: one over the reader's bar, a
   low one near the hint, or a fair one anywhere in the window. *)
let rec read_window steps ~around ~left ~previous =
  let m = steps.read_position ~around in
  log steps ("read " ^ score_text m ^ ".");
  match (m, agreeing ~around m) with
  | Some { point; score }, _ when score >= Sv_readers.Map_position.min_score ->
      Some point
  | _, Some p ->
      log steps "taking the read: near the hint, or fair inside the window.";
      Some p
  | _ when repeats previous m ->
      log steps "the read repeats the one before: the map shows nothing new.";
      None
  | _ when left <= 1 -> None
  | _ ->
      Input.wait steps.menu.submit Input.poll_ms;
      read_window steps ~around ~left:(left - 1) ~previous:m

(* When nothing stands near the hint, the player may be far from where the
   walk believes (stopped against a snow bank by the start, 15.02
   testing-16: 150 px from the hint, outside every window). One read over
   [wide_px] around the hint stands only over the reader's own bar. *)
let wide_px = 400.0

let wide_read steps ~around:((hint : Position.point), _) =
  let m = steps.read_position ~around:(hint, wide_px) in
  log steps ("wide read " ^ score_text m ^ ".");
  match m with
  | Some { point; score } when score >= Sv_readers.Map_position.min_score ->
      log steps "taking the wide read: the player is far from the hint.";
      Some point
  | _ -> None

let read_near_or_wide steps ~around =
  match read_window steps ~around ~left:reads ~previous:None with
  | Some p -> Some p
  | None -> wide_read steps ~around

let not_read steps =
  steps.menu.failed "map_position_not_read"
    (Printf.sprintf "SV map check: the map did not read in %d tries." reads)

let on_map steps ~around =
  let* () = fixed_view steps ~tries:view_tries in
  (* The map opens zoomed out; a ZR pressed while it is still opening is lost,
     and a read of the zoomed-out map scores wrong places near 0.7. The zoom
     stops at its closest, so a second ZR is harmless. *)
  Input.press_with zoom steps.menu.submit Wire.ZR;
  Input.press_with zoom steps.menu.submit Wire.ZR;
  Option.to_result ~none:(not_read steps)
    (read_near_or_wide steps ~around)

(* B closes the map; the overworld is waited for, with B again if not. *)
let close steps =
  Input.press_with click steps.menu.submit Wire.B;
  Overworld_menu.back_to_overworld ~battle_shown:steps.read_battle_menu
    steps.menu ~gap_ms:close_gap_ms

(* Y only from the overworld: a wild battle that began as the walk stopped
   is the walk's to fight, and Y on its menu opens a status view. *)
let from_overworld steps =
  if (steps.menu.read_screen ()).overworld then Ok ()
  else
    Error
      (steps.menu.failed "map_failed"
         "SV map check: no overworld to open the map from.")

let read steps ~around =
  let* () = from_overworld steps in
  let* () = Overworld_menu.open_map steps.menu in
  let found = on_map steps ~around in
  let* () = close steps in
  found

let read_point steps ~around:((p : Stick_walk.Map_leg.point), radius) =
  let around : Position.point * float = ({ x = p.x; y = p.y }, radius) in
  Result.map
    (fun ({ x; y } : Position.point) : Stick_walk.Map_leg.point -> { x; y })
    (read steps ~around)
