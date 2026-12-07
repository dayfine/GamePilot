module Input = Switch.Menu_input

type 'screen picker = {
  shown : 'screen -> bool;
  highlighted : 'screen -> int option;
  columns : int;
}

type error = Not_shown | Not_reached of int

let cell ~columns look = ((look - 1) mod columns, (look - 1) / columns)
let choice_release_ms = 500

let stick = function
  | Wire.Up -> Wire.stick 0. 1.
  | Wire.Down -> Wire.stick 0. (-1.)
  | Wire.Left -> Wire.stick (-1.) 0.
  | _ -> Wire.stick 1. 0.

let tilt_command s =
  let hold_ms = 150 and cooldown_ms = 500 in
  Wire.press ~left_stick:s ~hold_ms ~cooldown_ms []

(* One portrait per tilt; the D-pad does not move the cursor. *)
let tilt (steps : _ Input.game_steps) direction =
  match stick direction with
  | Ok s -> steps.submit [ tilt_command s ]
  | Error _ -> ()

let read_settled (steps : _ Input.game_steps) picker =
  let settled_reads = 14 and settled_gap_ms = 150 in
  let rec go previous n =
    if n >= settled_reads then None
    else
      let look = picker.highlighted (steps.read_screen ()) in
      if look <> None && look = previous then look
      else (
        Input.wait steps settled_gap_ms;
        go look (n + 1))
  in
  go None 0

let picked steps ~log look =
  log (Printf.sprintf "look %d: A." look);
  Input.press steps Wire.A choice_release_ms

(* One tilt toward [look] from [from], column first; false when there is no
   move. *)
let tilt_toward steps picker ~from look =
  let cell = cell ~columns:picker.columns in
  match Input.first_move ~from:(cell from) ~to_:(cell look) with
  | None -> false
  | Some d ->
      tilt steps d;
      true

(* A read with no highlight gets a left tilt, to make one show; A on the
   look. *)
let rec tilt_to_look steps ~log picker look ~unread attempt =
  let look_tries = 24 and max_unread = 6 in
  if attempt >= look_tries || unread > max_unread then Error (Not_reached look)
  else
    match read_settled steps picker with
    | None ->
        tilt steps Wire.Left;
        tilt_to_look steps ~log picker look ~unread:(unread + 1) (attempt + 1)
    | Some l when l = look ->
        picked steps ~log look;
        Ok ()
    | Some l ->
        if tilt_toward steps picker ~from:l look then
          tilt_to_look steps ~log picker look ~unread (attempt + 1)
        else Error (Not_reached look)

let pick steps ~log picker look =
  let picker_wait_ms = 20_000 in
  if not (Input.wait_for steps ~timeout_ms:picker_wait_ms picker.shown) then
    Error Not_shown
  else tilt_to_look steps ~log picker look ~unread:0 0

let message = function
  | Not_shown ->
      "the look picker did not show within 20 s of the choice before it."
  | Not_reached look ->
      Printf.sprintf "the look picker's highlight was not read on look %d." look
