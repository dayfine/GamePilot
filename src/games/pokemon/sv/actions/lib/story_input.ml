type submit = Wire.command list -> unit
type press_timing = { hold : int; release : int }

let button = { hold = 160; release = 840 }
let mash_timing = { hold = 80; release = 120 }
let stick_release_ms = 160
let poll_ms = 250
let wait submit ms = submit [ Wire.Wait { wait_ms = ms } ]

let press_with t submit b =
  submit [ Wire.press ~hold_ms:t.hold ~cooldown_ms:t.release [ b ] ]

let press = press_with button
let mount_timing = { hold = 160; release = 1500 }
let dismount_timing = { hold = 160; release = 1200 }

let plan_button : Sv_rules.Action.button -> Wire.button = function
  | A -> Wire.A
  | B -> Wire.B
  | X -> Wire.X
  | Y -> Wire.Y
  | L -> Wire.L
  | R -> Wire.R
  | Plus -> Wire.Plus
  | Minus -> Wire.Minus
  | Up -> Wire.Up
  | Down -> Wire.Down
  | Left -> Wire.Left
  | Right -> Wire.Right

let mount submit = press_with mount_timing submit Wire.Plus

let dismount ?(release_ms = dismount_timing.release) submit =
  press_with { dismount_timing with release = release_ms } submit Wire.Plus

let mash submit b ms =
  let n = ms / (mash_timing.hold + mash_timing.release) in
  submit
    (List.init n (fun _ ->
         Wire.press ~hold_ms:mash_timing.hold ~cooldown_ms:mash_timing.release
           [ b ]))

let stick submit (x, y) ms =
  match Wire.stick x y with
  | Ok s ->
      submit
        [
          Wire.press ~left_stick:s ~hold_ms:ms ~cooldown_ms:stick_release_ms [];
        ]
  | Error _ -> ()

let right_stick submit (x, y) ~hold_ms ~release_ms =
  match Wire.stick x y with
  | Ok s ->
      submit [ Wire.press ~right_stick:s ~hold_ms ~cooldown_ms:release_ms [] ]
  | Error _ -> ()

let stick_with ?(buttons = []) submit (x, y) ~hold_ms ~release_ms =
  match Wire.stick x y with
  | Ok s ->
      submit
        [ Wire.press ~left_stick:s ~hold_ms ~cooldown_ms:release_ms buttons ]
  | Error _ -> ()

(* The fork's first charge at Orthworm (PokemonSV_AutoStory_Segment_24.cpp,
   checkpoint 55): the stick forward 400 ms, then the left stick clicked and
   held with it for the rest, so the ride keeps dashing to the end. *)
let dash_lead_ms = 400

let dash_press ?(click = true) s ~hold_ms ~cooldown_ms =
  Wire.press ~left_stick:s ~hold_ms ~cooldown_ms
    (if click then [ Wire.LStick ] else [])

let dash_lead s ~hold_ms ~cooldown_ms =
  [
    dash_press ~click:false s ~hold_ms:dash_lead_ms ~cooldown_ms:0;
    dash_press s ~hold_ms:(hold_ms - dash_lead_ms) ~cooldown_ms;
  ]

let half_turn_deg = 180.
let full_turn_deg = 360.

(* [deg] as degrees right of [facing] (negative: left), in -180..180. *)
let relative_deg ~facing deg =
  Float.rem (deg -. facing +. half_turn_deg +. full_turn_deg) full_turn_deg
  -. half_turn_deg

(* The stick [deg] degrees right of the camera, at full tilt. *)
let steer_stick deg =
  let r = deg *. Float.pi /. half_turn_deg in
  Wire.stick (Float.sin r) (Float.cos r)

let dash_forward ?(stick_deg = 0.) submit ~hold_ms ~release_ms =
  Result.iter
    (fun s ->
      if hold_ms <= dash_lead_ms then
        submit [ dash_press ~click:false s ~hold_ms ~cooldown_ms:release_ms ]
      else submit (dash_lead s ~hold_ms ~cooldown_ms:release_ms))
    (steer_stick stick_deg)

(* The last [hold_ms] of [steer]'s holds: a resumed hold drops its start. *)
let rec steer_tail steer ~skip_ms =
  match steer with
  | [] -> []
  | (_, ms) :: rest when ms <= skip_ms -> steer_tail rest ~skip_ms:(skip_ms - ms)
  | (deg, ms) :: rest -> (deg, ms - skip_ms) :: rest

(* One leg of a steered dash; only an unresumed dash's first leg leads. *)
let steered_press ~lead ~cooldown_ms (deg, ms) =
  match steer_stick deg with
  | Error _ -> []
  | Ok s when lead && ms > dash_lead_ms -> dash_lead s ~hold_ms:ms ~cooldown_ms
  | Ok s -> [ dash_press s ~hold_ms:ms ~cooldown_ms ]

let dash_steered ~(legs : Sv_rules.Walk_args.leg list) ~release_ms submit
    ~hold_ms =
  let facing = match legs with l :: _ -> l.angle_deg | [] -> 0. in
  let steer =
    List.map
      (fun (l : Sv_rules.Walk_args.leg) ->
        (relative_deg ~facing l.angle_deg, l.walk_ms))
      legs
  in
  let total = List.fold_left (fun a (_, ms) -> a + ms) 0 steer in
  let tail = steer_tail steer ~skip_ms:(total - hold_ms) in
  let last = List.length tail - 1 in
  let press i leg =
    let cooldown_ms = if i = last then release_ms else 0 in
    steered_press ~lead:(i = 0 && hold_ms = total) ~cooldown_ms leg
  in
  submit (List.concat (List.mapi press tail))

let press_hold_ms = 160

let press_plan_button submit ~button ~count ~wait_ms =
  let cmd =
    Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:wait_ms
      [ plan_button button ]
  in
  submit (List.init count (fun _ -> cmd))

let mash_plan_button submit ~button ~duration_ms ~wait_ms =
  mash submit (plan_button button) duration_ms;
  if wait_ms > 0 then wait submit wait_ms

(* A centred right stick is left out of the press ([None]): the daemon
   centres it. *)
let right_tilt = function
  | 0., 0. -> Ok None
  | rx, ry -> Result.map Option.some (Wire.stick rx ry)

let stick_move_press ~release_ms
    ({ x; y; right_stick; hold_ms; jump; dash } : Sv_rules.Walk_args.stick_move)
    =
  let buttons =
    (if jump then [ Wire.B ] else []) @ if dash then [ Wire.LStick ] else []
  in
  let ( let* ) = Result.bind in
  let* left_stick = Wire.stick x y in
  let* right_stick = right_tilt right_stick in
  Ok
    (Wire.press ~left_stick ?right_stick ~hold_ms ~cooldown_ms:release_ms
       buttons)

let stick_move_presses ~release_ms moves =
  let press (move : Sv_rules.Walk_args.stick_move) later =
    if move.hold_ms <= 0 then later
    else
      Result.bind (stick_move_press ~release_ms move) (fun p ->
          Result.map (List.cons p) later)
  in
  List.fold_right press moves (Ok [])

let stick_move submit ~release_ms move =
  stick_move_presses ~release_ms [ move ]
  |> Result.map (List.iter (fun p -> submit [ p ]))

let wait_for ~submit ~now ~read ~timeout_ms check =
  let deadline = now () +. float_of_int timeout_ms in
  let rec go () =
    let s = read () in
    if check s then Some s
    else if now () >= deadline then None
    else (
      wait submit poll_ms;
      go ())
  in
  go ()
