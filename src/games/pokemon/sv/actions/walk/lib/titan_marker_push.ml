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

let rec wait_marker steps ~deadline =
  match steps.marker.read_icon () with
  | Some icon ->
      steps.log
        (Printf.sprintf "the Titan's marker shows at %.0f deg, %.0f px."
           icon.bearing_deg icon.distance_px);
      Shown
  | None ->
      if steps.marker.now () >= deadline then Not_shown
      else if steps.marker.push ~stick:(0., 0.) ~hold_ms:poll_ms then
        Left_overworld
      else wait_marker steps ~deadline

let until_shown steps =
  let deadline = steps.marker.now () +. float_of_int shown_wait_ms in
  match wait_marker steps ~deadline with
  | Shown | Left_overworld -> Ok ()
  | Not_shown ->
      Error
        (steps.failed "titan_marker_not_shown"
           (Printf.sprintf
              "the Titan's marker did not show on the minimap within %d s."
              (shown_wait_ms / ms_per_s)))

let not_started steps message =
  Error (steps.failed "battle_not_started" message)

let at_battle steps =
  match steps.read_battle_slot () with
  | None ->
      not_started steps
        "the path ended with no battle menu: the Titan was not met."
  | Some _ when steps.read_wild_battle () ->
      not_started steps
        "the battle menu shows a ball button: a wild battle, not the Titan's."
  | Some _ ->
      steps.log "the battle's menu shows no ball button: the Titan's.";
      Ok ()
