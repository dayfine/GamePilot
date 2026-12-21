(* Where this differs from the fork's SidHelper: English only (no language's
   extra A); the rival's default name picked with the D-pad's Down, as
   GamePilot's FRLG menus press, where the fork tilts the stick; the player's
   Start menu row found below BAG by name ({!Start_menu_names}) where the fork
   counts position 1; the TID read digit by digit
   ({!Frlg_text.Trainer_card_lines.tid_digit}) where the fork matches
   waterfilled digits; the card closed back to the overworld at the end. *)

open Frlg_readers
module M = Menu_input
module S = Frlg_rng.Sid_candidates

type plan = { target_advances : int; candidates : int; record_ids : bool }

type game_steps = {
  submit : Wire.command list -> unit;
  intro_ended : unit -> bool;
  open_trainer_card : unit -> bool;
  back_out : unit -> unit;
  read_tid : unit -> int option;
  close_card : unit -> unit;
  log : string -> unit;
}

type end_ =
  | Listed of int * S.candidate list
  | No_black_screen
  | No_trainer_card
  | Tid_unread

let card_attempts = 5

(* PokemonFRLG_SidHelper.cpp's waits. *)
let hold_ms = 200
let to_ok_release_ms = 300
let black_timeout_ms = 10_000
let after_intro_ms = 2000
let back_out_ms = 2000
let card_timeout_ms = 5000

(* GamePilot's own, as Trainer_card_money: the card fades in and flips before
   its digits read. *)
let tid_timeout_ms = 6000
let reread_ms = 300
let a ms = M.hold ~hold_ms ~cooldown_ms:ms Wire.A

(* The fork's A releases from the name screen: the name's OK, then Oak's lines
   and the rival's name list, long, short or mid by the text each waits on. *)
let ok_release_ms = 1800
let long_release_ms = 2300
let short_release_ms = 1050
let mid_release_ms = 1550

(* START puts the cursor on OK; its A starts the SID's wait; Oak's lines and
   the rival's default name (Down to it); the timed A; the A that ends the
   text and draws the IDs. *)
let name_screen_presses ~target_advances =
  [
    M.hold ~hold_ms ~cooldown_ms:to_ok_release_ms Wire.Start;
    a ok_release_ms;
    a long_release_ms;
    a short_release_ms;
    a mid_release_ms;
    M.hold ~hold_ms ~cooldown_ms:to_ok_release_ms Wire.Down;
    a short_release_ms;
    a mid_release_ms;
    a long_release_ms;
    a (S.timed_wait_ms ~target_advances);
    a 0;
  ]

let rec open_card steps n =
  if n > card_attempts then false
  else if steps.open_trainer_card () then true
  else (
    steps.log
      (Printf.sprintf "SID Finder: the Trainer Card did not show (try %d/%d)." n
         card_attempts);
    steps.back_out ();
    open_card steps (n + 1))

let list_candidates steps plan tid =
  let candidates =
    S.candidates ~tid ~target_advances:plan.target_advances
      ~count:plan.candidates
  in
  steps.log (Printf.sprintf "SID Finder: TID %d. Possible SIDs:" tid);
  List.iter (fun c -> steps.log ("  " ^ S.describe c)) candidates;
  Listed (tid, candidates)

let read_and_list steps plan =
  match steps.read_tid () with
  | None -> Tid_unread
  | Some tid ->
      let listed = list_candidates steps plan tid in
      steps.close_card ();
      listed

let run steps plan =
  steps.log
    (Printf.sprintf "SID Finder: target advance %d, delay %d ms."
       plan.target_advances
       (S.sid_delay_ms ~target_advances:plan.target_advances));
  steps.submit (name_screen_presses ~target_advances:plan.target_advances);
  if not (steps.intro_ended ()) then No_black_screen
  else if not (open_card steps 1) then No_trainer_card
  else read_and_list steps plan

let failure_code = function
  | Listed _ -> None
  | No_black_screen -> Some "sid_no_black_screen"
  | No_trainer_card -> Some "sid_no_trainer_card"
  | Tid_unread -> Some "sid_tid_unread"

let ( let* ) = Result.bind
let where = "sid_finder: "
let record_ids_arg = "record_ids"

let no_console =
  "sid_finder: record_ids keeps the ids per console, and the run's console is \
   not known: pass --console ID"

let target_sid plan candidates =
  List.find_map
    (fun (c : S.candidate) ->
      if c.advance = plan.target_advances then Some c.sid else None)
    candidates

let declared : Run_options.declared list =
  [
    {
      key = "target_advances";
      value = Int_range (S.min_target_advances, S.max_target_advances);
      presence = Default (string_of_int S.default_target_advances);
      doc =
        "the advance the trainer IDs are drawn at; odd. Arbitrary unless you \
         aim for a given TID/SID pair";
    };
    {
      key = "candidates";
      value = Int_range (S.min_candidates, S.max_candidates);
      presence = Default (string_of_int S.default_candidates);
      doc = "how many SIDs to list around the target";
    };
  ]

let option_or_arg ~options ~default ~low ~high key args =
  match Run_options.int options key with
  | Some n when n >= low && n <= high -> Ok n
  | _ -> Wild_rng_plan.opt_int ~where ~default ~low ~high key args

let decode ~options args =
  let* target_advances =
    option_or_arg ~options ~default:S.default_target_advances
      ~low:S.min_target_advances ~high:S.max_target_advances "target_advances"
      args
  in
  let* candidates =
    option_or_arg ~options ~default:S.default_candidates ~low:S.min_candidates
      ~high:S.max_candidates "candidates" args
  in
  let* record_ids =
    Json_field.bool_or ~where ~default:false record_ids_arg args
  in
  let* () =
    Result.map_error (fun e -> where ^ e) (S.check_target target_advances)
  in
  Ok { target_advances; candidates; record_ids }

(* The game's steps. *)

let wait ms = ignore (Effects.submit [ Wire.Wait { wait_ms = ms } ])
let black m = (Screen_facts.of_measurements m).fade = Black
let not_black m = not (black m)

(* The black screen's end, going on without it as the fork does. *)
let after_black ~log () =
  (match Effects.await ~timeout_ms:black_timeout_ms not_black with
  | Holds _ -> ()
  | Timeout -> log "SID Finder: the black screen did not end; going on anyway.");
  wait after_intro_ms

let await_intro ~log () =
  match Effects.await ~timeout_ms:black_timeout_ms black with
  | Timeout -> false
  | Holds _ ->
      after_black ~log ();
      true

let intro_ended ~log () =
  Effects.with_probes Screen_facts.probes (await_intro ~log)

(* The player's name reads as no row: it is the row below BAG, whatever came
   before (no POKéDEX nor POKéMON on a new game). *)
let player_row () =
  match Start_menu_names.row_of "BAG" (Start_menu_names.read_rows ()) with
  | Some bag -> bag + 1
  | None -> 1

let card_front () =
  Effects.with_probes Trainer_card_front.probes (fun () ->
      match
        Effects.await ~timeout_ms:card_timeout_ms Trainer_card_front.front_shown
      with
      | Holds _ -> true
      | Timeout -> false)

let open_trainer_card () =
  Menu_cursor.open_start_menu ();
  Menu_cursor.choose ~code:"no_start_menu" Menu_cursor.start_menu
    (player_row ()) ~taken:Menu_cursor.start_menu_taken;
  card_front ()

let tid_of_digits digits =
  if List.length digits = Frlg_text.Trainer_card_lines.tid_digits then
    int_of_string_opt (String.concat "" (List.rev digits))
  else None

let read_once () =
  tid_of_digits
    (Frlg_text.Number_reading.read_cells
       ~max_score:Frlg_text.Trainer_card_lines.tid_max_score
       (Text_data.glyphs ()) Frlg_text.Trainer_card_lines.tid_digit
       ~max_cells:Frlg_text.Trainer_card_lines.tid_digits)

let rec until_read deadline =
  match read_once () with
  | Some tid -> Some tid
  | None when Effects.now () > deadline -> None
  | None ->
      wait reread_ms;
      until_read deadline

let read_tid () = until_read (Effects.now () +. float tid_timeout_ms)

let live_game_steps ~log =
  {
    submit =
      (fun commands -> ignore (Effects.submit commands : Wire.batch_done));
    intro_ended = intro_ended ~log;
    open_trainer_card;
    back_out = (fun () -> M.mash Wire.B back_out_ms);
    read_tid;
    close_card = (fun () -> Trainer_card_money.close ~log);
    log;
  }

(* The TID and the target's SID kept as the console's ids, for the RNG
   programs that follow on this save. *)
let write_ids ~log ~console_id ~game plan tid candidates =
  let* sid =
    Option.to_result ~none:"no SID at the target" (target_sid plan candidates)
  in
  let* () = Trainer_ids.record ~console_id ~game ~tid ~sid in
  Ok
    (log
       (Printf.sprintf "SID Finder: TID %d and SID %d kept for %s's %s." tid sid
          console_id game))

let record ~log ~console_id ~game plan = function
  | Listed (tid, candidates) ->
      Result.iter_error
        (fun e -> M.fail ~repeats:true "sid_not_recorded" e)
        (write_ids ~log ~console_id ~game plan tid candidates)
  | No_black_screen | No_trainer_card | Tid_unread -> ()

let run_live ~log ~console_id ~game plan () =
  let end_ = run (live_game_steps ~log) plan in
  Option.iter
    (fun code -> M.fail ~repeats:true code "SID Finder")
    (failure_code end_);
  Option.iter (fun id -> record ~log ~console_id:id ~game plan end_) console_id

let always_repeats (cause : Pokemon_engine.Failure.cause) =
  { cause with repeats = true }

let cause code e = Pokemon_engine.Failure.cause ~repeats:true code e

(* Keeping the ids needs the console they belong to, known before a press. *)
let recording_console ~console_id plan =
  match (plan.record_ids, console_id) with
  | false, _ -> Ok None
  | true, Some id -> Ok (Some id)
  | true, None -> Error no_console

let checked ~options ~console_id args =
  let* plan = decode ~options args |> Result.map_error (cause "bad_args") in
  let* console_id =
    recording_console ~console_id plan |> Result.map_error (cause "no_console")
  in
  Ok (plan, console_id)

let sid_finder ~log ~options ~console_id (_ : Pokemon_engine.Plan.event) args =
  let* plan, console_id = checked ~options ~console_id args in
  let game = Wild_rng_plan.version_of_options options in
  Result.map_error always_repeats (M.run (run_live ~log ~console_id ~game plan))

let handlers ~log ~options ~console_id =
  [ ("sid_finder", sid_finder ~log ~options ~console_id) ]
