let ( let* ) = Result.bind

type leg = { stick_deg : float; hold_ms : int }

let chunk_ms = 300
let release_ms = 400
let half_turn_deg = 180.
let rad_per_deg = Float.pi /. half_turn_deg

let rec cut leg =
  if leg.hold_ms <= 0 then []
  else if leg.hold_ms <= chunk_ms then [ leg ]
  else
    { leg with hold_ms = chunk_ms }
    :: cut { leg with hold_ms = leg.hold_ms - chunk_ms }

let chunks legs = List.concat_map cut legs

let bad_stick e =
  Engine_run.Failure.cause "bad_stick" ("SV aim chain: the stick: " ^ e)

(* A dash is one click of the left stick, on the second chunk: SV toggles the
   dash on and keeps it to the release, as a hand drive does. *)
let queue (steps : Steer_ride.game_steps) ~dash { stick_deg; hold_ms } =
  let a = stick_deg *. rad_per_deg in
  let* s =
    Result.map_error bad_stick (Wire.stick (Float.sin a) (Float.cos a))
  in
  let buttons = if dash then [ Wire.LStick ] else [] in
  Ok (steps.queue [ Wire.press ~left_stick:s ~hold_ms ~cooldown_ms:0 buttons ])

(* Each chunk queued while the one before it runs; at the end of each the
   overworld is looked at, and a battle stops the queueing. *)
let rec run (steps : Steer_ride.game_steps) ~dash ~t0 ~ends ~total = function
  | [] ->
      steps.wait_until ends;
      Ok total
  | c :: rest ->
      let* () = queue steps ~dash c in
      steps.wait_until ends;
      after_chunk steps ~t0 ~ends ~total c rest

and after_chunk steps ~t0 ~ends ~total c rest =
  if steps.overworld () then
    run steps ~dash:false ~t0 ~ends:(ends +. float_of_int c.hold_ms) ~total rest
  else Ok (int_of_float (ends -. t0))

(* The first chunk unclicked: a dash starts from a ride's stick alone. *)
let ride (steps : Steer_ride.game_steps) ~dash legs =
  let total = List.fold_left (fun t l -> t + max 0 l.hold_ms) 0 legs in
  match chunks legs with
  | [] -> Ok 0
  | first :: rest ->
      let t0 = steps.now () in
      let* () = queue steps ~dash:false first in
      let* held =
        run steps ~dash ~t0 ~ends:(t0 +. float_of_int first.hold_ms) ~total rest
      in
      Sv_actions.Story_input.wait steps.submit release_ms;
      Ok held
