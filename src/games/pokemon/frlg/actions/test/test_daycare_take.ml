(* Daycare_take: its args, and a take over fake game steps: the take-back
   between two party reads, the member missing after it failing the take. *)

let case name input expectation = { Table_test.name; input; expectation }

let decoded json () =
  match Frlg_actions.Daycare_take.decode (Yojson.Safe.Util.to_assoc json) with
  | Ok { species; last } -> if last then species ^ " (last)" else species
  | Error e -> "error: " ^ e

(* Fake steps: the party reads [reads] in turn; each step is logged. *)
let taken ~reads species () =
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
      take_back = (fun () -> call "take");
    }
  in
  let result =
    match Frlg_actions.Daycare_take.take steps species with
    | Ok party -> "ok " ^ String.concat "," party
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  String.concat "; " (List.rev !calls) ^ " -> " ^ result

let six = [ "a"; "b"; "c"; "d"; "e"; "f" ]

let cases =
  [
    case "take: read, take back, read again"
      (taken
         ~reads:
           [ [ "pidgeotto"; "ditto" ]; [ "pidgeotto"; "ditto"; "blastoise" ] ]
         "blastoise")
      "read; take; read -> ok pidgeotto,ditto,blastoise";
    case "not back after: fails"
      (taken ~reads:[ [ "pidgeotto" ]; [ "pidgeotto"; "ditto" ] ] "blastoise")
      "read; take; read -> daycare_not_taken: the party reads pidgeotto, ditto \
       after the Day Care, not pidgeotto, blastoise";
    case "a full party: nothing pressed"
      (taken ~reads:[ six ] "ditto")
      "read -> daycare_party_full: no party room for the member";
    case "args"
      (decoded (`Assoc [ ("species", `String "Blastoise") ]))
      "blastoise";
    case "args: the last one"
      (decoded
         (`Assoc [ ("species", `String "scyther"); ("last", `Bool true) ]))
      "scyther (last)";
    case "args: none"
      (decoded (`Assoc []))
      "error: daycare_take.species is missing.";
  ]

let () = Table_test.run "daycare_take" cases
