module Far_band = Sv_readers.Far_band

type stage = In_battle_menu | After_flee

type game_steps = {
  kept_view : unit -> Sv_readers.Gray_pgm.t option;
  read_view : unit -> Sv_readers.Gray_pgm.t option;
  turn : x:float -> hold_ms:int -> unit;
  log : string -> unit;
}

type error =
  | No_kept_view
  | View_unread of int
  | Camera_still of float
  | Not_within of float

let tolerance_deg = 3.
let most_taps = 4
let still_deg = 1.

let stage_name = function
  | In_battle_menu -> "battle menu"
  | After_flee -> "after the flee"

let error_text = function
  | No_kept_view -> "no view was kept before the battle"
  | View_unread taps ->
      Printf.sprintf "the view does not match the kept one (after %d taps)" taps
  | Camera_still yaw ->
      Printf.sprintf "a tap left the camera %.1f degrees off: it did not turn"
        yaw
  | Not_within yaw ->
      Printf.sprintf "%d taps left the camera %.1f degrees off" most_taps yaw

let half_turn_deg = 180.
let radians_of_degrees = Float.pi /. half_turn_deg

(* The yaw's pixels at the picture's centre, as the tap rate counts them. *)
let pixels_of yaw_deg =
  Sv_readers.Yaw_compass.default_config.focal_px
  *. Float.tan (Float.abs yaw_deg *. radians_of_degrees)

(* A camera turned right of the kept view turns back left. *)
let tap steps rate yaw_deg =
  let hold_ms =
    Camera_aim.tap_ms rate (int_of_float (Float.round (pixels_of yaw_deg)))
  in
  steps.turn ~x:(if yaw_deg > 0. then -1. else 1.) ~hold_ms

(* A tap that left the yaw where the last one did. *)
let unmoved ~last yaw =
  match last with Some l -> Float.abs (l -. yaw) < still_deg | None -> false

let read_yaw steps ~reference =
  Option.bind (steps.read_view ()) (fun current ->
      Option.map
        (fun (r : Far_band.reading) -> r.yaw_deg)
        (Far_band.measure ~reference ~current))

let rec settle steps rate ~reference ~taps ~last =
  match read_yaw steps ~reference with
  | None -> Error (View_unread taps)
  | Some yaw when Float.abs yaw <= tolerance_deg -> Ok yaw
  | Some yaw when unmoved ~last yaw -> Error (Camera_still yaw)
  | Some yaw when taps >= most_taps -> Error (Not_within yaw)
  | Some yaw ->
      steps.log
        (Printf.sprintf "pre-battle view: %.1f degrees off, tapping." yaw);
      tap steps rate yaw;
      settle steps rate ~reference ~taps:(taps + 1) ~last:(Some yaw)

let face_kept_view steps rate stage =
  let result =
    match steps.kept_view () with
    | None -> Error No_kept_view
    | Some reference -> settle steps rate ~reference ~taps:0 ~last:None
  in
  steps.log
    (match result with
    | Ok yaw ->
        Printf.sprintf "pre-battle view (%s): back within %.1f degrees."
          (stage_name stage) yaw
    | Error e ->
        Printf.sprintf "pre-battle view (%s): %s; going on." (stage_name stage)
          (error_text e));
  result
