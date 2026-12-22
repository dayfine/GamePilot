(* Day Care take-back: pret's DayCare_EventScript with two raised, "Should I
   return your POKéMON?" YES, ShowDaycareLevelMenu's list (row 1 or row 2),
   "It'll cost $N" YES, then "Here's your POKéMON" and a NO (the settle's B)
   to taking the other back. Her list has no reader, so the row is picked by
   cursor count (row 1 is A, row 2 is Down then A), and the party read after
   is the check. *)

module J = Json_field
module M = Menu_input
module Failure = Pokemon_engine.Failure

let name = "daycare_take"
let party_size = 6
let row_first = 1
let row_second = 2

(* Her list comes up after YES; an A sooner is dropped. *)
let list_wait_ms = 1500
let list_press_ms = 300

(* How long the last take waits for her fee question. *)
let fee_wait_ms = 3000

type args = { species : string; row : int; last : bool }

let decode args =
  let where = "daycare_take." in
  let ( let* ) = Result.bind in
  let* species = J.string ~where "species" args in
  let* row =
    if J.has "row" args then J.int ~where "row" args else Ok row_first
  in
  let* last = J.bool_or ~where ~default:false "last" args in
  if row <> row_first && row <> row_second then
    Error "daycare_take.row must be 1 or 2"
  else if last && row <> row_first then
    Error "daycare_take: \"last\": true has no list, so \"row\" cannot be 2"
  else Ok { species = String.lowercase_ascii species; row; last }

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

let take_back_from_list ~log ~row () =
  log (Printf.sprintf "Day Care: take back row %d on her list." row);
  M.start_talk ~code:"daycare_no_talk" "the Day Care lady's talk";
  M.answer_yes ~code:"daycare_no_question" ~taken:no_screen
    "the Day Care lady's return question";
  ignore
    (Effects.submit [ Wire.Wait { wait_ms = list_wait_ms } ] : Wire.batch_done);
  if row = row_second then M.press ~cooldown_ms:list_press_ms Wire.Down;
  M.press ~cooldown_ms:list_press_ms Wire.A;
  M.answer_yes ~code:"daycare_no_fee" ~taken:no_screen "the Day Care lady's fee";
  M.settle_back ~label:"Day Care" ~log

(* pret's OneMonInDaycare: "We can raise one more" NO, "take your POKéMON back"
   YES, and with one raised no list: her fee comes next. *)
let take_back_last ~log () =
  log "Day Care: take back the last one.";
  M.start_talk ~code:"daycare_no_talk" "the Day Care lady's talk";
  M.answer_no ~code:"daycare_no_question"
    "the Day Care lady's raise-another question";
  M.answer_yes ~code:"daycare_no_question" ~taken:no_screen
    "the Day Care lady's return question";
  (* A fast YES can take the fee's YES with it: her fee is
     answered if it still shows, and the party read after is the check. *)
  ignore (M.answer_yes_if_asked ~timeout_ms:fee_wait_ms : bool);
  M.settle_back ~label:"Day Care" ~log

let take_back ~log ~row ~last () =
  if last then take_back_last ~log () else take_back_from_list ~log ~row ()

let read_party ~log () =
  Party_summary.read ~log
    ~read_level:(fun _ -> false)
    ~read_moves:(fun _ -> false)
    ()
  |> List.map (fun (m : Room_policy.member) -> m.species)

let take_live ~log ~party { species; row; last } () =
  let steps =
    { read_party = read_party ~log; take_back = take_back ~log ~row ~last }
  in
  match take steps species with
  | Ok after ->
      party := Party_roster.of_list after;
      log ("Day Care: party now " ^ String.concat ", " after ^ ".")
  | Error cause -> M.raise_error (Error cause)

let run ~log ~party (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok args -> M.run (take_live ~log ~party args)

let handlers ~log ~party = [ (name, run ~log ~party) ]
