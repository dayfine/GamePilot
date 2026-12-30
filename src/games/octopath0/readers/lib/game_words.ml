type 'a t = (string * 'a) list

let main_menu = "選單"
let recovery = "恢復技能"
let formation = "編組隊伍"
let items = "道具"
let healing_items = "道具"
let landing = "登陸"
let received = "收到"
let no_escape = [ "無法脫逃"; "無法脱逃" ]
let escaped = [ "順利脫逃"; "顺利脱逃" ]
let every spellings said = List.map (fun word -> (word, said)) spellings

(* The larger kinds' names go on with （大） or （特大）, and the item for the
   whole party puts 全體 inside the name; the closing bracket is left out since
   it reads as either width. *)
let larger name =
  List.concat_map
    (fun bracket -> [ name ^ bracket ^ "大"; name ^ bracket ^ "特大" ])
    [ "（"; "(" ]

(* How the hint of the item under the hand starts; it covers the next row. *)
let item_hint = "賦予我方"

let healing_item_names =
  List.map (fun i -> (Healing_item.name i, Some i)) Healing_item.all
  @ every
      (item_hint :: "恢復全體SP的李子"
      :: List.concat_map
           (fun i -> larger (Healing_item.name i))
           Healing_item.all)
      None

let names party = List.map (fun (c : Character.t) -> (c.name, c)) party
