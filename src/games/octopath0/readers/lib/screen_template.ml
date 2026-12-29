type t = Menu_hand | Boost_lower | Boost_raise | Lock | Boat | Octopus_lookout

let all = [ Menu_hand; Boost_lower; Boost_raise; Lock; Boat; Octopus_lookout ]
let folder = "src/games/octopath0/assets/templates"

let file = function
  | Menu_hand -> "menu_hand.png"
  | Boost_lower -> "boost_lower.png"
  | Boost_raise -> "boost_raise.png"
  | Lock -> "lock.png"
  | Boat -> "boat.png"
  | Octopus_lookout -> "octopus_lookout.png"

type names = t -> string

let probe ~names ~picture ~id t box =
  match Switch.Native_box.probe_box ~picture box with
  | None -> []
  | Some box ->
      [
        Wire.template_ncc_probe ~id ~box ~delivery:Every ~template:(names t) ();
      ]

(* Where they show, the pictures score 0.80 or more on 1080p captures and 720p
   recordings; elsewhere 0.69 at most (test_scenes.ml prints both). The hands
   reach 0.79 elsewhere, so each is read only on its own page ([Ship_menu]). *)
let least_score = 0.75

let shows m id =
  match Effects.probe m id with
  | Some (Wire.Template_ncc { score; _ }) -> score >= least_score
  | _ -> false

let top m id =
  match Effects.probe m id with
  | Some (Wire.Template_ncc { score; y; _ }) when score >= least_score ->
      Some (y *. float_of_int Switch.Native_box.frame_height)
  | _ -> None
