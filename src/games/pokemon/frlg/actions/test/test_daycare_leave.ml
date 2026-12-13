(* Daycare_leave: the party slot each member is picked from, as the party menu
   shows it after the ones before have gone, and its args. *)

let case name input expectation = { Table_test.name; input; expectation }

let slots party species () =
  match Frlg_actions.Daycare_leave.pick_slots party species with
  | Ok l -> String.concat " " (List.map string_of_int l)
  | Error e -> "error: " ^ e

let decoded json () =
  match Frlg_actions.Daycare_leave.decode (Yojson.Safe.Util.to_assoc json) with
  | Ok l -> String.concat " " l
  | Error e -> "error: " ^ e

let party =
  [ "parasect"; "scyther"; "blastoise"; "pidgeotto"; "oddish"; "ditto" ]

let cases =
  [
    case "one member" (slots party [ "blastoise" ]) "3";
    case "two: the second moved up by the first"
      (slots party [ "blastoise"; "ditto" ])
      "3 5";
    case "two, the later first: no shift"
      (slots party [ "ditto"; "blastoise" ])
      "6 3";
    case "the first of a species twice"
      (slots [ "ditto"; "pidgey"; "ditto" ] [ "ditto"; "ditto" ])
      "1 2";
    case "missing" (slots party [ "mew" ]) "error: mew is not in the party";
    case "three"
      (slots party [ "ditto"; "oddish"; "scyther" ])
      "error: the Day Care raises 2, not more";
    case "args: a list"
      (decoded
         (`Assoc [ ("species", `List [ `String "Blastoise"; `String "ditto" ]) ]))
      "blastoise ditto";
    case "args: one string"
      (decoded (`Assoc [ ("species", `String "ditto") ]))
      "ditto";
    case "args: none"
      (decoded (`Assoc [ ("species", `List []) ]))
      "error: daycare_leave.species names 0, not 1 or 2";
  ]

let () = Table_test.run "daycare_leave" cases
