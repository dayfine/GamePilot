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

(* A console's users: a Fly user recorded, the game saved, then a deposit
   and a reload; [after] the steps, the users read by a new run. *)
let kept_across_runs () =
  let path = fresh_path "kept" in
  let log _ = () in
  let run =
    Party_field_moves.for_console ~path ~log ~console_id:(Some "b") ()
  in
  Party_field_moves.record run ~move:"fly" ~slot:3 ~species:"";
  Party_field_moves.saved run;
  Party_field_moves.invalidate ~log ~why:"deposit" run;
  let after_deposit = Field_move_users.to_text (Party_field_moves.users run) in
  Party_field_moves.back_to_save run;
  let restored = Field_move_users.to_text (Party_field_moves.users run) in
  let next =
    Party_field_moves.for_console ~path ~log ~console_id:(Some "b") ()
  in
  let other =
    Party_field_moves.for_console ~path ~log ~console_id:(Some "a") ()
  in
  Printf.sprintf "deposit '%s', reload '%s', next run '%s', other console '%s'"
    after_deposit restored
    (Field_move_users.to_text (Party_field_moves.users next))
    (Field_move_users.to_text (Party_field_moves.users other))

(* Recorded after the save: not kept, and a reload goes back to the save's. *)
let unsaved_not_kept () =
  let path = fresh_path "unsaved" in
  let log _ = () in
  let run =
    Party_field_moves.for_console ~path ~log ~console_id:(Some "b") ()
  in
  Party_field_moves.record run ~move:"surf" ~slot:2 ~species:"lapras";
  Party_field_moves.back_to_save run;
  let next =
    Party_field_moves.for_console ~path ~log ~console_id:(Some "b") ()
  in
  Printf.sprintf "reload '%s', next run '%s'"
    (Field_move_users.to_text (Party_field_moves.users run))
    (Field_move_users.to_text (Party_field_moves.users next))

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
      case "kept per console across a deposit, a reload and a new run"
        kept_across_runs
        "deposit '', reload 'fly=3:', next run 'fly=3:', other console ''";
      case "a user found since the save: a reload forgets it, nothing kept"
        unsaved_not_kept "reload '', next run ''";
    ]
