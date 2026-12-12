open Sv_rules.Walk_args
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

let num_of_json = function
  | `Float f -> Some f
  | `Int n -> Some (float_of_int n)
  | _ -> None

let in_unit v = Float.is_finite v && v >= -1. && v <= 1.

let move ?(right_stick = (0., 0.)) (x, y) hold_ms =
  { x; y; right_stick; hold_ms; jump = false; dash = false }

let check_stick_move ~where idx ?(right = (`Int 0, `Int 0)) a b hold_ms =
  match List.map num_of_json [ a; b; fst right; snd right ] with
  | [ Some x; Some y; Some rx; Some ry ]
    when List.for_all in_unit [ x; y; rx; ry ] && hold_ms >= 0 ->
      Ok (move ~right_stick:(rx, ry) (x, y) hold_ms)
  | _ ->
      F.error
        "%ssticks[%d] must be [x, y, hold_ms] or [x, y, right x, right y, \
         hold_ms], each tilt in [-1, 1]."
        where idx

let named_stick_move ~where idx name hold_ms =
  match stick_of_direction name with
  | Some stick when hold_ms >= 0 -> Ok (move stick hold_ms)
  | Some _ -> F.error "%ssticks[%d]'s hold_ms must be non-negative." where idx
  | None ->
      F.error
        "%ssticks[%d]: unknown direction %S (expected forward, back, left or \
         right)."
        where idx name

(* The shared [[degrees, ms]] leg ({!Engine_rules.Stick_leg}), tilted as the
   daemon tilts a leg's stick. *)
let leg_stick_move ~where idx leg_json =
  let* { angle_deg; walk_ms } =
    Engine_plan_format.Stick_leg_decode.leg ~where idx leg_json
  in
  match Switch.Stick_tilt.toward ~degrees:angle_deg with
  | Ok stick when walk_ms >= 0 -> Ok (move (stick :> float * float) walk_ms)
  | Ok _ -> F.error "%ssticks[%d]'s hold_ms must be non-negative." where idx
  | Error e -> F.error "%ssticks[%d]: %s" where idx e

let plain ~where idx = function
  | [ (`Int _ | `Float _); `Int _ ] as leg ->
      leg_stick_move ~where idx (`List leg)
  | [ `String name; `Int hold_ms ] -> named_stick_move ~where idx name hold_ms
  | [ a; b; `Int hold_ms ] -> check_stick_move ~where idx a b hold_ms
  | [ a; b; rx; ry; `Int hold_ms ] ->
      check_stick_move ~where idx ~right:(rx, ry) a b hold_ms
  | _ ->
      F.error
        "%ssticks[%d] must be [direction, hold_ms], [degrees, hold_ms], [x, y, \
         hold_ms] or [x, y, right x, right y, hold_ms], with \"jump\" or \
         \"dash\" after."
        where idx

(* A last ["jump"] or ["dash"] sets that flag on the move before it. *)
let flagged ~where idx items =
  match List.rev items with
  | `String "jump" :: rest ->
      let+ m = plain ~where idx (List.rev rest) in
      { m with jump = true }
  | `String "dash" :: rest ->
      let+ m = plain ~where idx (List.rev rest) in
      { m with dash = true }
  | _ -> plain ~where idx items

let decode ~where idx = function
  | `List items -> flagged ~where idx items
  | _ -> plain ~where idx []
