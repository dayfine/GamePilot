type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
type style = Face_then_walk | Steer
type move = { legs : leg list; style : style; wait_before_ms : int }

type end_event = Engine_rules.Stick_endpoint.t =
  | Fade_white
  | Fade_black
  | Dialog
  | Prompt

type until = Scene | Event of end_event | Talk of { after_legs : bool }

type t = {
  move : move;
  until : until option;
  earliest_end_ms : int;
  heading_deg : float option;
  to_starter : bool;
}

let end_event_name = Engine_rules.Stick_endpoint.name
let end_event_of_name = Engine_rules.Stick_endpoint.of_name
let styles = [ ("face_then_walk", Face_then_walk); ("steer", Steer) ]
let style_of_name name = List.assoc_opt name styles

let until = function
  | None -> []
  | Some Scene -> [ "until scene" ]
  | Some (Event e) -> [ "until " ^ end_event_name e ]
  | Some (Talk { after_legs }) ->
      [ (if after_legs then "into a talk after the legs" else "into a talk") ]

let to_string { move; until = u; earliest_end_ms; heading_deg; to_starter } =
  String.concat " "
    (("walk" :: List.map Engine_rules.Stick_leg.to_string move.legs)
    @ (if move.style = Steer then [ "steer" ] else [])
    @ (if move.wait_before_ms > 0 then
         [ Printf.sprintf "after %d ms" move.wait_before_ms ]
       else [])
    @ (match heading_deg with
      | Some h -> [ Printf.sprintf "facing %.0f" h ]
      | None -> [])
    @ (if to_starter then [ "or the starter's own" ] else [])
    @ until u
    @
    if earliest_end_ms > 0 then
      [ Printf.sprintf "not before %d ms" earliest_end_ms ]
    else [])
