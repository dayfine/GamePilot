open Pokemon_rules
module F = Json_field
open Engine_postcondition
open Engine_plan_format.Plan_fields

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so promises with two bad fields report the
   same one. *)

let money_range ~where obj : (Money.t, string) result =
  let* min = F.int ~where "min" obj in
  let* max = F.int ~where "max" obj in
  if min > max then F.error "%smin %d is above max %d." where min max
  else Ok (Money.Range { min; max })

(* [where] ends in "money.": the error names the object. *)
let money ~where obj : (Money.t, string) result =
  let* () = known_fields_only ~where [ "min"; "max"; "spent" ] obj in
  let money = String.sub where 0 (String.length where - 1) in
  let range = F.has "min" obj || F.has "max" obj in
  match (F.has "spent" obj, range) with
  | true, true -> F.error "%s: give min and max, or spent, not both." money
  | true, false ->
      Result.map (fun n -> Money.Spent n) (F.int ~where "spent" obj)
  | false, true -> money_range ~where obj
  | false, false -> F.error "%s: give min and max, or spent." money

(* The keys naming a count: one of them, with how each reads. *)
let count_keys exact =
  [
    (exact, fun n -> Count.Exactly n);
    ("gained", fun n -> Count.Gained n);
    ("used", fun n -> Count.Gained (-n));
    ("at_least", fun n -> Count.At_least n);
  ]

(* [where] ends in a dot: the error names the object. *)
let count ~where ~exact obj =
  let keys = count_keys exact in
  match List.filter (fun (key, _) -> F.has key obj) keys with
  | [ (key, of_int) ] -> Result.map of_int (F.int ~where key obj)
  | _ ->
      F.error "%s: give one of %s."
        (String.sub where 0 (String.length where - 1))
        (String.concat ", " (List.map fst keys))

let bag_count ~where obj : (Postconditions.bag_count, string) result =
  let* () =
    known_fields_only ~where
      [ "item"; "quantity"; "gained"; "used"; "at_least" ]
      obj
  in
  let* count = count ~where ~exact:"quantity" obj in
  let+ bag_item = F.string ~where "item" obj in
  { Postconditions.bag_item; count }

(* A number, exactly that many; or an object with a count: [key]'s (coins,
   caught). *)
let total key ~where obj =
  match F.find key obj with
  | None -> Ok None
  | Some (`Int n) -> Ok (Some (Count.Exactly n))
  | Some (`Assoc obj) ->
      let where = where ^ key ^ "." in
      let* () =
        known_fields_only ~where [ "exactly"; "gained"; "used"; "at_least" ] obj
      in
      Result.map Option.some (count ~where ~exact:"exactly" obj)
  | Some _ -> F.error "%s%s is not a number or a JSON object." where key

let knows ~where obj : (Postconditions.knows, string) result =
  let* () = known_fields_only ~where [ "species"; "moves" ] obj in
  let* moves = F.field ~where "moves" obj in
  let* moves = F.strings (where ^ "moves") moves in
  let+ species = F.string ~where "species" obj in
  { Postconditions.species; moves }

let level ~where obj : (Postconditions.level, string) result =
  let* () = known_fields_only ~where [ "species"; "min" ] obj in
  let* min = F.int ~where "min" obj in
  let+ species = F.string ~where "species" obj in
  { Postconditions.species; min }

let mark_names = [ "held_item"; "mail"; "none" ]

let marks ~where key obj =
  let path = where ^ key in
  let* value = F.field ~where key obj in
  let* names = F.strings path value in
  let+ () =
    F.iter_list
      (fun name ->
        if not (List.mem name mark_names) then
          F.error "%s: %s is not held_item, mail or none." path name
        else Ok ())
      names
  in
  names

let postcondition_fields =
  [
    "position";
    "party";
    "party_includes";
    "party_slots";
    "items";
    "coins";
    "caught";
    "money";
    "flags";
    "knows";
    "levels";
    "marks";
  ]

let lists ~where obj =
  let* marks = optional ~where "marks" obj marks in
  let* levels = F.records ~where "levels" obj level in
  let* knows = F.records ~where "knows" obj knows in
  let+ flags =
    Option.fold ~none:(Ok [])
      ~some:(F.strings (where ^ "flags"))
      (F.find "flags" obj)
  in
  (marks, levels, knows, flags)

let postconditions ~where obj : (Postconditions.t, string) result =
  let* () = known_fields_only ~where postcondition_fields obj in
  let nested key read =
    let* fields = F.object_opt ~where key obj in
    F.map_option (fun o -> read ~where:(where ^ key ^ ".") o) fields
  in
  let* marks, levels, knows, flags = lists ~where obj in
  let* money = nested "money" money in
  let* caught = total "caught" ~where obj in
  let* coins = total "coins" ~where obj in
  let* items = F.records ~where "items" obj bag_count in
  let* party = Party_decode.party ~where obj in
  let+ position = nested "position" Pose_decode.grid_pose in
  {
    Postconditions.position;
    party;
    items;
    coins;
    caught;
    money;
    flags;
    knows;
    levels;
    marks;
  }
