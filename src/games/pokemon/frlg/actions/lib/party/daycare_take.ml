(* Day Care take-back: pret's DayCare_EventScript with two raised, "Should I
   return your POKéMON?" YES, ShowDaycareLevelMenu's list, "It'll cost $N"
   YES, then "Here's your POKéMON" and a NO (the settle's B) to taking the
   other back. Her list has no reader, and an A on the question's last page
   can take YES and then the list's first row before a reader could see it:
   only that row is taken, and the party read after is the check. *)

module J = Json_field
module M = Menu_input
module Failure = Pokemon_engine.Failure

let name = "daycare_take"
let party_size = 6

(* Her list comes up after YES; an A sooner is dropped. *)
let list_wait_ms = 1500
let list_press_ms = 300

let decode args =
  J.string ~where:"daycare_take." "species" args
  |> Result.map String.lowercase_ascii

type game_steps = { read_party : unit -> string list; take_back : unit -> unit }

let not_taken ~after ~expected =
  Printf.sprintf "the party reads %s after the Day Care, not %s"
    (String.concat ", " after)
    (String.concat ", " expected)

let check_taken ~before ~after species =
  let expected = before @ [ species ] in
  if after = expected then Ok after
  else Error (Failure.cause "daycare_not_taken" (not_taken ~after ~expected))

let take steps species =
  let before = steps.read_party () in
  if List.length before >= party_size then
    Error (Failure.cause "daycare_party_full" "no party room for the member")
  else (
    steps.take_back ();
    check_taken ~before ~after:(steps.read_party ()) species)

let no_screen _ = false

let take_back ~log () =
  log "Day Care: take back the first on her list.";
  M.press Wire.A;
  M.answer_yes ~code:"daycare_no_question" ~taken:no_screen
    "the Day Care lady's return question";
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = list_wait_ms } ] : Wire.batch_done);
  M.press ~cooldown_ms:list_press_ms Wire.A;
  M.answer_yes ~code:"daycare_no_fee" ~taken:no_screen "the Day Care lady's fee";
  M.settle_back ~label:"Day Care" ~log

let read_party ~log () =
  Party_summary.read ~log
    ~read_level:(fun _ -> false)
    ~read_moves:(fun _ -> false)
    ()
  |> List.map (fun (m : Room_policy.member) -> m.species)

let take_live ~log ~party species () =
  match
    take { read_party = read_party ~log; take_back = take_back ~log } species
  with
  | Ok after ->
      party := Party_roster.of_list after;
      log ("Day Care: party now " ^ String.concat ", " after ^ ".")
  | Error cause -> M.raise_error (Error cause)

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok species -> M.run (take_live ~log ~party species)

let handlers ~log ~party = [ (name, run ~log ~party) ]
