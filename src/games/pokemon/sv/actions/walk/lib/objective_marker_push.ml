type game_steps = {
  marker : Gym_icon_push.game_steps;
  read_battle_slot : unit -> int option;
  read_wild_battle : unit -> bool;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let poll_ms = 500
let shown_wait_ms = 40_000
let ms_per_s = 1000

(* What a wait for the marker ended on. *)
type waited = Shown | Left_overworld | Not_shown

let log_shown steps (icon : Sv_readers.Minimap_gym_icon.icon) =
  steps.log
    (Printf.sprintf "the objective's marker shows at %.0f deg, %.0f px."
       icon.bearing_deg icon.distance_px)

(* A still stick between reads, raced against the overworld leaving. *)
let rec wait_marker steps ~deadline =
  match steps.marker.read_icon () with
  | Some icon ->
      log_shown steps icon;
      Shown
  | None when steps.marker.now () >= deadline -> Not_shown
  | None when steps.marker.push ~stick:(0., 0.) ~hold_ms:poll_ms ->
      Left_overworld
  | None -> wait_marker steps ~deadline

let not_shown_text =
  Printf.sprintf
    "the objective's marker did not show on the minimap within %d s."
    (shown_wait_ms / ms_per_s)

let until_shown steps =
  let deadline = steps.marker.now () +. float_of_int shown_wait_ms in
  match wait_marker steps ~deadline with
  | Shown | Left_overworld -> Ok ()
  | Not_shown ->
      Error (steps.failed "objective_marker_not_shown" not_shown_text)

(* The ride at the marker: the stick on its bearing, read again after each
   400 ms push with no stop between, for at most 60 s; no read for 3 s is a
   lost marker. *)
let near_px = 15.
let near_push_ms = 400
let near_limit_ms = 60_000
let near_lost_ms = 3000
let jump_px = 45.

(* The last read kept: its bearing and distance, and when. *)
type seen = { bearing : float; distance : float; at : float }

(* A read 45 px or more from the last one is another orange mark (the
   destination's flag at the minimap's edge read as the marker with the
   marker under the player's arrow): not taken. *)
let same_marker ~last (icon : Sv_readers.Minimap_gym_icon.icon) =
  match last with
  | None -> true
  | Some seen -> Float.abs (icon.distance_px -. seen.distance) <= jump_px

let fresh_read steps ~last ~now =
  match steps.marker.read_icon () with
  | Some icon when same_marker ~last icon ->
      Some { bearing = icon.bearing_deg; distance = icon.distance_px; at = now }
  | _ -> None

let not_near steps message =
  Error (steps.failed "objective_marker_not_near" message)

(* Close by, the hexagon turns yellow and the read stops (lost at 65 px): the
   rest is one hold on the last bearing, as long as the swim takes for that
   distance (3 s for 65 px reached the marker). *)
let fade_px = 75.
let coast_ms_per_px = 46.

let coast steps (seen : seen) =
  let hold_ms = int_of_float (seen.distance *. coast_ms_per_px) in
  steps.log
    (Printf.sprintf
       "the objective's marker turned at %.0f px: on for %d ms on %.0f deg."
       seen.distance hold_ms seen.bearing);
  let stick = Gym_icon_push.stick_of_bearing seen.bearing in
  let (_ : bool) = steps.marker.push ~stick ~hold_ms in
  Ok ()

let limit_text =
  Printf.sprintf "the objective's marker was not reached within %d s."
    (near_limit_ms / ms_per_s)

let lost_text (seen : seen) =
  Printf.sprintf
    "the objective's marker read nothing for %d s (last %.0f px away)."
    (near_lost_ms / ms_per_s) seen.distance

(* What a ride step does with a read: stop there, or push on [seen]. *)
type step = Done of (unit, Engine_run.Failure.cause) result | Push of seen

(* No fresh read: coast in when close, fail once lost, else push on. *)
let unread_step steps ~now = function
  | None -> Done (not_near steps "no objective's marker on the minimap.")
  | Some seen when seen.distance <= fade_px -> Done (coast steps seen)
  | Some seen when now -. seen.at > float_of_int near_lost_ms ->
      Done (not_near steps (lost_text seen))
  | Some seen -> Push seen

let next_step steps ~deadline ~now ~fresh ~last =
  match fresh with
  | Some seen when seen.distance <= near_px ->
      steps.log
        (Printf.sprintf "at the objective's marker (%.0f px)." seen.distance);
      Done (Ok ())
  | _ when now >= deadline -> Done (not_near steps limit_text)
  | None -> unread_step steps ~now last
  | Some seen ->
      steps.log
        (Printf.sprintf "the objective's marker at %.0f deg, %.0f px."
           seen.bearing seen.distance);
      Push seen

let rec ride_near steps ~deadline ~last =
  let now = steps.marker.now () in
  let fresh = fresh_read steps ~last ~now in
  match next_step steps ~deadline ~now ~fresh ~last with
  | Done result -> result
  | Push seen ->
      let stick = Gym_icon_push.stick_of_bearing seen.bearing in
      if steps.marker.push ~stick ~hold_ms:near_push_ms then (
        steps.log "the overworld went on the way to the marker.";
        Ok ())
      else ride_near steps ~deadline ~last:(Some seen)

let until_near steps =
  let deadline = steps.marker.now () +. float_of_int near_limit_ms in
  ride_near steps ~deadline ~last:None

let not_started steps message =
  Error (steps.failed "battle_not_started" message)

(* A Titan may show an intro scene for several seconds after its talk before
   its battle's menu (Iron Treads); others come at once (Great Tusk). *)
let battle_wait_ms = 20_000
let battle_poll_ms = 1_000

let rec await_battle_slot steps ~deadline =
  match steps.read_battle_slot () with
  | Some slot -> Some slot
  | None when steps.marker.now () >= deadline -> None
  | None ->
      ignore (steps.marker.push ~stick:(0., 0.) ~hold_ms:battle_poll_ms);
      await_battle_slot steps ~deadline

let no_battle_text =
  Printf.sprintf
    "the path ended with no battle menu within %d s: the Titan was not met."
    (battle_wait_ms / ms_per_s)

let at_battle steps =
  let deadline = steps.marker.now () +. float_of_int battle_wait_ms in
  match await_battle_slot steps ~deadline with
  | None -> not_started steps no_battle_text
  | Some _ when steps.read_wild_battle () ->
      not_started steps
        "the battle menu shows a ball button: a wild battle, not the Titan's."
  | Some _ ->
      steps.log "the battle's menu shows no ball button: the Titan's.";
      Ok ()
