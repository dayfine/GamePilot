(* The field move users: their text and its reading (the fork's
   PokemonFRLG_AutoStoryPartyRoster_Tests.cpp, test_users_text_round_trip and
   test_unreadable_users_text_dropped), the save's copy, and the copy kept on
   disk per console. *)

open Frlg_actions

let case name input expectation = { Table_test.name; input; expectation }
let users_of text = (Field_move_users.parse text).users
let text users () = Field_move_users.to_text users

let found users move () =
  match Field_move_users.find users move with
  | Some { slot; species } -> Printf.sprintf "%d:%s" slot species
  | None -> "none"

let two =
  Field_move_users.(
    record
      (record empty ~move:"fly" ~slot:3 ~species:"pidgey")
      ~move:"cut" ~slot:2 ~species:"")

let unreadable =
  Field_move_users.parse
    " strength = 1 : blastoise \
     ,fly=x:pidgey,surf=7:lapras,=2:oddish,junk,cut=0:oddish,flash=2:Bad \
     Name,,"

let rejected () = string_of_int (List.length unreadable.rejected)

(* A file of its own for each case, in the test's directory. *)
let fresh_path name =
  let path = Filename.concat (Sys.getcwd ()) (name ^ ".json") in
  if Sys.file_exists path then Sys.remove path;
  path

let quiet _ = ()
let text_of run = Field_move_users.to_text (Party_field_moves.users run)

let run_on ~path console =
  Party_field_moves.for_console ~path ~log:quiet ~console_id:(Some console) ()

type kept = {
  after_deposit : string;
  after_reload : string;
  next_run : string;
  other_console : string;
}
(* What console b's users are after each step: a Fly user recorded, the game
   saved, a deposit, a reload, then new runs on consoles b and a. *)

let kept =
  lazy
    (let path = fresh_path "kept" in
     let run = run_on ~path "b" in
     Party_field_moves.record run ~move:"fly" ~slot:3 ~species:"";
     Party_field_moves.saved run;
     Party_field_moves.invalidate ~log:quiet ~why:"deposit" run;
     let after_deposit = text_of run in
     Party_field_moves.back_to_save run;
     {
       after_deposit;
       after_reload = text_of run;
       next_run = text_of (run_on ~path "b");
       other_console = text_of (run_on ~path "a");
     })

type unsaved = { reloaded : string; next : string }
(* A user found since the save: the users after a reload, and those a new run
   reads. *)

let unsaved =
  lazy
    (let path = fresh_path "unsaved" in
     let run = run_on ~path "b" in
     Party_field_moves.record run ~move:"surf" ~slot:2 ~species:"lapras";
     Party_field_moves.back_to_save run;
     { reloaded = text_of run; next = text_of (run_on ~path "b") })

let fact lazy_value field () = field (Lazy.force lazy_value)

let () =
  Table_test.run "field_move_users"
    [
      case "the text: by move, slots from 1" (text two) "cut=2:,fly=3:pidgey";
      case "the text reads back the same"
        (text (users_of "cut=2:,fly=3:pidgey"))
        "cut=2:,fly=3:pidgey";
      case "a record replaces the move's user"
        (found
           (Field_move_users.record two ~move:"fly" ~slot:1 ~species:"")
           "fly")
        "1:";
      case "forget" (found (Field_move_users.forget two "fly") "fly") "none";
      case "a readable entry among unreadable ones is kept"
        (found unreadable.users "strength")
        "1:blastoise";
      case "only it" (text unreadable.users) "strength=1:blastoise";
      case "the unreadable ones are rejected" rejected "6";
      case "empty text: no users" (text (users_of "")) "";
      case "after a deposit: nobody" (fact kept (fun k -> k.after_deposit)) "";
      case "a reload restores the save's users"
        (fact kept (fun k -> k.after_reload))
        "fly=3:";
      case "a new run on the console reads the saved users"
        (fact kept (fun k -> k.next_run))
        "fly=3:";
      case "another console reads nothing"
        (fact kept (fun k -> k.other_console))
        "";
      case "a user found since the save: a reload forgets it"
        (fact unsaved (fun u -> u.reloaded))
        "";
      case "a user found since the save: a new run reads nothing"
        (fact unsaved (fun u -> u.next))
        "";
    ]
