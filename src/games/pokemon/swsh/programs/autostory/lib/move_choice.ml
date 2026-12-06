let fight_open_ms = 800
let cursor_ms = 250
let max_up = 3
let mash_timeout_ms = 60_000
let press_hold_ms = 100

let presses ~up =
  ((Wire.A, fight_open_ms) :: List.init up (fun _ -> (Wire.Up, cursor_ms)))
  @ [ (Wire.A, cursor_ms) ]

let up_of_args obj =
  match Json_field.find "up" obj with
  | Some (`Int n) when n >= 0 && n <= max_up -> Ok n
  | _ -> Error "choose_move args: up must be an integer from 0 to 3."

let ( let* ) = Result.bind

let run (steps : Mash_control.game_steps) ~up =
  let* () =
    Mash_control.mash_until_battle steps ~b_after_a:false
      ~timeout_ms:mash_timeout_ms
  in
  steps.submit
    (List.map
       (fun (button, wait) ->
         Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:wait [ button ])
       (presses ~up));
  steps.log (Printf.sprintf "SwSh battle: Fight, Up x%d, A." up);
  Ok ()
