(* Daycare_take: its args, and a take over fake game steps: the take-back
   between two party reads, the member missing after it failing the take. *)

let case name input expectation = { Table_test.name; input; expectation }

let decoded json () =
  match Frlg_actions.Daycare_take.decode (Yojson.Safe.Util.to_assoc json) with
  | Ok { species; row } -> Printf.sprintf "%s row %d" species row
  | Error e -> "error: " ^ e

(* Fake steps: the party reads [reads] in turn; each step is logged. *)
let taken ~reads species row () =
  let calls = ref [] and reads = ref reads in
  let call s = calls := s :: !calls in
  let steps : Frlg_actions.Daycare_take.game_steps =
    {
      read_party =
        (fun () ->
          call "read";
          match !reads with
          | r :: rest ->
              reads := rest;
              r
          | [] -> []);
      take_back = (fun ~row -> call (Printf.sprintf "take row %d" row));
    }
  in
  let result =
    match Frlg_actions.Daycare_take.take steps { species; row } with
    | Ok party -> "ok " ^ String.concat "," party
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  String.concat "; " (List.rev !calls) ^ " -> " ^ result

let six = [ "a"; "b"; "c"; "d"; "e"; "f" ]

let cases =
  [
    case "take: read, take back, read again"
      (taken ~reads:[ [ "pidgeotto" ]; [ "pidgeotto"; "ditto" ] ] "ditto" 1)
      "read; take row 1; read -> ok pidgeotto,ditto";
    case "not back after: fails"
      (taken ~reads:[ [ "pidgeotto" ]; [ "pidgeotto"; "blastoise" ] ] "ditto" 1)
      "read; take row 1; read -> daycare_not_taken: the party reads pidgeotto, \
       blastoise after the Day Care, not pidgeotto, ditto";
    case "a full party: nothing pressed"
      (taken ~reads:[ six ] "ditto" 1)
      "read -> daycare_party_full: no party room for the member";
    case "args"
      (decoded (`Assoc [ ("species", `String "Ditto"); ("row", `Int 1) ]))
      "ditto row 1";
    case "args: row 2"
      (decoded (`Assoc [ ("species", `String "ditto"); ("row", `Int 2) ]))
      "error: daycare_take.row 2, not 0 or 1";
  ]

let () = Table_test.run "daycare_take" cases
