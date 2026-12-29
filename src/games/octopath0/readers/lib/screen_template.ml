type t =
  | Turn_name of Party_member.t
  | Card_name of Party_member.t
  | Healing_name of Party_member.t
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

let turn_names : Party_member.t list =
  [ Healer; Netter; Decoy; Thief; Collector ]

let all =
  List.map (fun m -> Turn_name m) turn_names
  @ List.map (fun m -> Card_name m) Party_member.all
  @ [
      Healing_name Healer;
      Healing_name Reviver;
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

let role : Party_member.t -> string = function
  | Healer -> "healer"
  | Reviver -> "reviver"
  | Netter -> "netter"
  | Netter_reserve -> "netter_reserve"
  | Decoy -> "decoy"
  | Thief -> "thief"
  | Collector -> "collector"
  | Collector_reserve -> "collector_reserve"

let stem = function
  | Turn_name m -> "turn_" ^ role m
  | Card_name m -> "card_" ^ role m
  | Healing_name m -> "healing_" ^ role m
  | Page_main_menu -> "page_main_menu"
  | Page_recovery -> "page_recovery"
  | Page_formation -> "page_formation"
  | Page_items -> "page_items"
  | Items_tab -> "items_tab"
  | Item_name Sp_plum -> "item_sp_plum"
  | Item_name Revive_olive -> "item_revive_olive"
  | Menu_hand -> "menu_hand"
  | Boost_lower -> "boost_lower"
  | Boost_raise -> "boost_raise"
  | Message_received -> "message_received"
  | Message_no_escape -> "message_no_escape"
  | Message_escaped -> "message_escaped"
  | Prompt_land -> "prompt_land"
  | Prompt_land_near -> "prompt_land_near"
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

(* The pictures score 0.81 or more where they show and 0.74 at most elsewhere,
   on 1080p captures and on a 720p recording. *)
let least_score = 0.8

let shows m id =
  match Effects.probe m id with
  | Some (Wire.Template_ncc { score; _ }) -> score >= least_score
  | _ -> false

let top m id =
  match Effects.probe m id with
  | Some (Wire.Template_ncc { score; y; _ }) when score >= least_score ->
      Some (y *. float_of_int Switch.Native_box.frame_height)
  | _ -> None
