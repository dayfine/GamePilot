(* Daycare_leave: the party slot each member is picked from, as the party menu
   shows it after the ones before have gone, its args, and the steps a leave
   takes over fake game steps: the stores in order and the party read again,
   a member still in it failing the leave. *)

let case name input expectation = { Table_test.name; input; expectation }

let slots party species () =
  match Frlg_actions.Daycare_leave.pick_slots party species with
  | Ok l -> String.concat " " (List.map string_of_int l)
  | Error e -> "error: " ^ e

let decoded json () =
  match Frlg_actions.Daycare_leave.decode (Yojson.Safe.Util.to_assoc json) with
  | Ok l -> String.concat " " l
  | Error e -> "error: " ^ e

(* Fake steps: the party reads [reads] in turn; each step is logged. *)
let left ?(ditto_there = false) ~reads species () =
  let calls = ref [] and reads = ref reads in
  let call s = calls := s :: !calls in
  let steps : Frlg_actions.Daycare_leave.game_steps =
    {
      read_party =
        (fun () ->
          call "read";
          match !reads with
          | r :: rest ->
              reads := rest;
              r
          | [] -> []);
      open_party = (fun () -> call "open");
      store = (fun ~slot s -> call (Printf.sprintf "store %d %s" slot s));
      to_next_party = (fun () -> call "next");
      settle = (fun () -> call "settle");
    }
  in
  let result =
    match Frlg_actions.Daycare_leave.leave ~ditto_there steps species with
    | Ok party -> "ok " ^ String.concat "," party
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  String.concat "; " (List.rev !calls) ^ " -> " ^ result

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
    case "leave one: open, store, settle, read again"
      (left ~reads:[ [ "pidgeotto"; "ditto" ]; [ "pidgeotto" ] ] [ "ditto" ])
      "read; open; store 2 ditto; settle; read -> ok pidgeotto";
    case "ditto=party, a Ditto present: both left, two offers"
      (left
         ~reads:[ party; [ "parasect"; "scyther"; "pidgeotto"; "oddish" ] ]
         [ "blastoise"; "ditto" ])
      "read; open; store 3 blastoise; next; store 5 ditto; settle; read -> ok \
       parasect,scyther,pidgeotto,oddish";
    case "still in the party after: fails"
      (left
         ~reads:[ [ "pidgeotto"; "ditto" ]; [ "pidgeotto"; "ditto" ] ]
         [ "ditto" ])
      "read; open; store 2 ditto; settle; read -> daycare_not_left: the party \
       reads pidgeotto, ditto after the Day Care, not pidgeotto: ditto not \
       left";
    case "not in the party: nothing pressed"
      (left ~reads:[ [ "pidgeotto" ] ] [ "ditto" ])
      "read -> daycare_no_member: ditto is not in the party";
    case "a Ditto said to be there is in the party: nothing left"
      (left ~ditto_there:true ~reads:[ party ] [ "blastoise" ])
      "read -> daycare_ditto_in_party: a Ditto is in the party; pass \
       ditto=party, or box a spare one";
    case "a Ditto said to be there and not in the party: the parent left"
      (left ~ditto_there:true
         ~reads:[ [ "pidgeotto"; "blastoise" ]; [ "pidgeotto" ] ]
         [ "blastoise" ])
      "read; open; store 2 blastoise; settle; read -> ok pidgeotto";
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
