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

let dash_lead_ms = 408
let dash_click_ms = 102

let dash_forward submit ~hold_ms ~release_ms =
  let rest_ms = hold_ms - dash_lead_ms - dash_click_ms in
  match Wire.stick 0. 1. with
  | Error _ -> ()
  | Ok _ when rest_ms <= 0 -> stick_with submit (0., 1.) ~hold_ms ~release_ms
  | Ok up ->
      let hold ?(buttons = []) ms cooldown_ms =
        Wire.press ~left_stick:up ~hold_ms:ms ~cooldown_ms buttons
      in
      submit
        [
          hold dash_lead_ms 0;
          hold ~buttons:[ Wire.LStick ] dash_click_ms 0;
          hold rest_ms release_ms;
        ]

let stick_move submit ~release_ms
    ({ x; y; hold_ms; jump } : Sv_rules.Walk_args.stick_move) =
  let buttons = if jump then [ Wire.B ] else [] in
  if hold_ms > 0 then stick_with ~buttons submit (x, y) ~hold_ms ~release_ms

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
