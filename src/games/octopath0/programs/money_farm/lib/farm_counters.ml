type kind = Collector_fell | Not_paid | Many_fell | Went_elsewhere

let kind : Reset_rule.reason -> kind = function
  | Collector_down -> Collector_fell
  | No_money -> Not_paid
  | Too_many_down _ -> Many_fell
  | Lost _ -> Went_elsewhere

let labels =
  [
    (Collector_fell, "Resets: money taker fell first");
    (Not_paid, "Resets: skill took no money");
    (Many_fell, "Resets: too many fell");
    (Went_elsewhere, "Resets: walk or battle went wrong");
  ]

let resets_by_reason resets =
  List.filter_map
    (fun (k, label) ->
      match List.length (List.filter (fun r -> kind r = k) resets) with
      | 0 -> None
      | n -> Some (Wire.Watch.counter label (string_of_int n)))
    labels

let pace ~minutes paid =
  if paid = 0 then []
  else
    [
      Wire.Watch.counter "Minutes per paid round"
        (Printf.sprintf "%.1f" (minutes /. float_of_int paid));
    ]

let rows ~minutes (goal : Money_farm.goal) (p : Money_farm.progress) =
  let row = Wire.Watch.counter in
  let number label n = row label (string_of_int n) in
  let resets = List.length p.resets in
  [
    row "Rounds paid" (Printf.sprintf "%d of %d" p.paid goal.paid_rounds);
    number "Rounds played" (p.paid + resets);
    number "Resets" resets;
  ]
  @ resets_by_reason p.resets
  @ [ number "Items used" p.items_used; number "Money earned" p.earned ]
  @ pace ~minutes p.paid
