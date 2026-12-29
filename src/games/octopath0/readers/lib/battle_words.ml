type boost = Unboosted | Partly | Full
type message = Money_received | Escape_failed | Escaped

type t = {
  actor : Character.t option;
  boost : boost option;
  message : message option;
}

let id t = "octopath0.battle." ^ Screen_template.file t
let name_id = "octopath0.battle.name"
let name_box : Switch.Native_box.t = { x = 1090; y = 590; w = 240; h = 48 }
let message_id = "octopath0.battle.message"
let message_box : Switch.Native_box.t = { x = 780; y = 200; w = 360; h = 46 }

let messages =
  (Game_words.received, Money_received)
  :: Game_words.every Game_words.no_escape Escape_failed
  @ Game_words.every Game_words.escaped Escaped

let badges : (Screen_template.t * Switch.Native_box.t) list =
  [
    (Boost_lower, { x = 1395; y = 585; w = 90; h = 60 });
    (Boost_raise, { x = 1530; y = 585; w = 90; h = 60 });
  ]

let probes ~names ~picture =
  Screen_text.probe ~picture ~id:name_id name_box
  @ Screen_text.probe ~picture ~id:message_id message_box
  @ List.concat_map
      (fun (t, box) -> Screen_template.probe ~names ~picture ~id:(id t) t box)
      badges

let shows m t = Screen_template.shows m (id t)

let boost m =
  match (shows m Boost_lower, shows m Boost_raise) with
  | false, true -> Some Unboosted
  | true, true -> Some Partly
  | true, false -> Some Full
  | false, false -> None

let read ~party m =
  {
    actor = Screen_text.find (Game_words.names party) m name_id;
    boost = boost m;
    message = Screen_text.find messages m message_id;
  }
