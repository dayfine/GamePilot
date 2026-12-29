type boost = Unboosted | Partly | Full
type message = Money_received | Escape_failed | Escaped

type t = {
  actor : Party_member.t option;
  boost : boost option;
  message : message option;
}

let id t = "octopath0.battle." ^ Screen_template.file t
let name_box : Switch.Native_box.t = { x = 1090; y = 570; w = 240; h = 85 }
let message_box : Switch.Native_box.t = { x = 780; y = 195; w = 360; h = 55 }

let messages =
  [
    (Screen_template.Message_received, Money_received);
    (Message_no_escape, Escape_failed);
    (Message_escaped, Escaped);
  ]

let boxes : (Screen_template.t * Switch.Native_box.t) list =
  List.map
    (fun m -> (Screen_template.Turn_name m, name_box))
    Screen_template.turn_names
  @ List.map (fun (t, _) -> (t, message_box)) messages
  @ [
      (Boost_lower, { x = 1395; y = 585; w = 90; h = 60 });
      (Boost_raise, { x = 1530; y = 585; w = 90; h = 60 });
    ]

let probes ~names ~picture =
  List.concat_map
    (fun (t, box) -> Screen_template.probe ~names ~picture ~id:(id t) t box)
    boxes

let shows m t = Screen_template.shows m (id t)

let boost m =
  match (shows m Boost_lower, shows m Boost_raise) with
  | false, true -> Some Unboosted
  | true, true -> Some Partly
  | true, false -> Some Full
  | false, false -> None

let read m =
  {
    actor =
      List.find_opt
        (fun who -> shows m (Turn_name who))
        Screen_template.turn_names;
    boost = boost m;
    message =
      List.find_map
        (fun (t, said) -> if shows m t then Some said else None)
        messages;
  }
