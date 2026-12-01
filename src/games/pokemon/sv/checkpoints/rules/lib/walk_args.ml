type leg = Engine_rules.Stick_leg.t = { angle_deg : float; walk_ms : int }
type mode = Directional | Directional_spam_a
type until = Dialog of mode
type t = { legs : leg list; until : until option }

let mode_name = function
  | Directional -> "directional"
  | Directional_spam_a -> "directional_spam_a"

let mode_of_name name =
  List.find_opt
    (fun mode -> mode_name mode = name)
    [ Directional; Directional_spam_a ]

let until_words = function
  | None -> []
  | Some (Dialog mode) -> [ "until dialog"; mode_name mode ]

let to_string { legs; until } =
  String.concat " "
    (("walk" :: List.map Engine_rules.Stick_leg.to_string legs)
    @ until_words until)
