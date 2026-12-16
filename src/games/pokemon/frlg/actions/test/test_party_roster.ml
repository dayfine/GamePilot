(* The party as reckoned: a catch standing in for the plan's species. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }
let party = Party_roster.of_list [ "blastoise"; "meowth" ]
let stood = Party_roster.stand_in party ~for_:"cubone" "meowth"

let standing_in roster species () =
  Option.value (Party_roster.standing_in roster species) ~default:"none"

let cases =
  [
    case "the stand-in for the missing target"
      (standing_in stood "cubone")
      "meowth";
    case "no stand-in recorded" (standing_in party "cubone") "none";
    case "another species has none" (standing_in stood "marowak") "none";
    case "the target back in the party: itself"
      (standing_in (Party_roster.add stood "cubone") "cubone")
      "none";
    case "the stand-in deposited: none"
      (standing_in (Party_roster.remove stood "meowth") "cubone")
      "none";
    case "the members unchanged"
      (fun () -> String.concat "," (Party_roster.to_list stood))
      "blastoise,meowth";
  ]

let event : Pokemon_engine.Plan.event =
  {
    id = "evolve";
    kind = Named_action [];
    way = None;
    why = "";
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

(* evolve_catch on cubone with --options evolve=marowak:28, the party [stood]:
   how it ended and what it logged. *)
let evolve_catch () =
  let logs = ref [] in
  let options =
    Result.get_ok
      (Run_options.check [ Evolve_catch.declared ] [ ("evolve", "marowak:28") ])
  in
  let handlers =
    Candy_actions.handlers
      ~log:(fun l -> logs := l :: !logs)
      ~party:(ref stood) ~options
  in
  let args =
    Result.get_ok
      (Json_field.as_object ""
         (Yojson.Safe.from_string {|{"species": "cubone"}|}))
  in
  let ended =
    match (List.assoc "evolve_catch" handlers) event args with
    | Ok () -> "ok"
    | Error c -> Pokemon_engine.Failure.cause_to_string c
  in
  (ended, String.concat "; " (List.rev !logs))

let evolve_cases =
  [
    case "evolve_catch of a stand-in: no candy, ok"
      (fun () -> fst (evolve_catch ()))
      "ok";
    case "evolve_catch of a stand-in: the log names both"
      (fun () -> snd (evolve_catch ()))
      "Evolve catch: meowth was caught in cubone's place; kept as caught.";
  ]

let () = Table_test.run "party_roster" (cases @ evolve_cases)
