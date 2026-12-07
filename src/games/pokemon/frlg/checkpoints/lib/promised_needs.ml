module Postconditions = Pokemon_engine.Postconditions
open Need

let party = function
  | Some { Postconditions.party = Some (Party_in_order l); _ } ->
      [ Party_in_order l ]
  | Some { party = Some (Party_includes { members; slots }); _ } ->
      [ Party_includes { members; slots } ]
  | _ -> []

let money = function
  | Some { Postconditions.money = Some (Range { min; max }); _ } ->
      [ Money_between { min; max } ]
  | _ -> []

(* A count promised before: an exact count or a floor carries over; a gain
   says nothing of the save's count. *)
let promised_count ({ bag_item = item; count } : Postconditions.bag_count) =
  match count with
  | Engine_postcondition.Count.Exactly count ->
      Some (Item_exactly { item; count })
  | Engine_postcondition.Count.At_least count ->
      Some (Item_at_least { item; count; for_ = "promised before" })
  | Engine_postcondition.Count.Gained _ -> None

let items before =
  Option.fold ~none:[]
    ~some:(fun (p : Postconditions.t) -> List.filter_map promised_count p.items)
    before
