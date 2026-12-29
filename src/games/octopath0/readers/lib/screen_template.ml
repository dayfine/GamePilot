type t =
  | Turn_name of Character.t
  | Card_name of Character.t
  | Healing_name of Character.t
  | Page_main_menu
  | Page_recovery
  | Page_formation
  | Page_items
  | Items_tab
  | Item_name of Healing_item.t
  | Menu_hand
  | Boost_lower
  | Boost_raise
  | Message_received
  | Message_no_escape
  | Message_escaped
  | Prompt_land
  | Prompt_land_near
  | Boat
  | Octopus_lookout

let all (cast : Party_cast.t) =
  List.map (fun c -> Turn_name c) cast.actors
  @ List.map (fun c -> Card_name c) cast.members
  @ List.map (fun c -> Healing_name c) cast.healers
  @ [
      Page_main_menu;
      Page_recovery;
      Page_formation;
      Page_items;
      Items_tab;
      Item_name Sp_plum;
      Item_name Revive_olive;
      Menu_hand;
      Boost_lower;
      Boost_raise;
      Message_received;
      Message_no_escape;
      Message_escaped;
      Prompt_land;
      Prompt_land_near;
      Boat;
      Octopus_lookout;
    ]

let folder = "src/games/octopath0/assets/templates"
let language = "zh-Hant"
let written stem = language ^ "/" ^ stem

let name_of (c : Character.t) shown =
  written (String.concat "/" [ "characters"; c.pictures; shown ])

let stem = function
  | Turn_name c -> name_of c "turn"
  | Card_name c -> name_of c "card"
  | Healing_name c -> name_of c "healing"
  | Page_main_menu -> written "page_main_menu"
  | Page_recovery -> written "page_recovery"
  | Page_formation -> written "page_formation"
  | Page_items -> written "page_items"
  | Items_tab -> written "items_tab"
  | Item_name Sp_plum -> written "item_sp_plum"
  | Item_name Revive_olive -> written "item_revive_olive"
  | Message_received -> written "message_received"
  | Message_no_escape -> written "message_no_escape"
  | Message_escaped -> written "message_escaped"
  | Prompt_land -> written "prompt_land"
  | Prompt_land_near -> written "prompt_land_near"
  | Menu_hand -> "menu_hand"
  | Boost_lower -> "boost_lower"
  | Boost_raise -> "boost_raise"
  | Boat -> "boat"
  | Octopus_lookout -> "octopus_lookout"

let file t = stem t ^ ".png"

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
