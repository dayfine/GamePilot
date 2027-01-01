(* The new game's choices that need no screen, as the fork's AutoStory tests
   (PokemonFRLG_AutoStory_Tests.cpp) check them: what the intro does on a
   naming screen, and the RIGHT presses that set an option. *)

open Frlg_actions
module N = New_game_intro

let case name input expectation = { Table_test.name; input; expectation }

let step_text = function
  | N.Player_keyboard -> "player keyboard"
  | Rival_keyboard -> "rival keyboard"
  | Rival_preset row -> Printf.sprintf "rival preset (row %d)" row
  | None_ -> "none"

let name_step name screen ~keyboards_seen ~presets_picked expectation =
  case name
    (fun () -> step_text (N.name_step screen ~keyboards_seen ~presets_picked))
    expectation

let presses name values ~current ~target expectation =
  case name
    (fun () ->
      match Game_options.right_presses values ~current ~target with
      | Some n -> Printf.sprintf "%d RIGHT" n
      | None -> "no presses")
    expectation

let speeds = [ "SLOW"; "MID"; "FAST" ]
let gender_text = function N.Boy -> "boy" | N.Girl -> "girl"

let gender_case name pairs expectation =
  let opts =
    List.fold_left
      (fun acc (k, v) -> Run_options.set acc k v)
      Run_options.none pairs
  in
  case name (fun () -> gender_text (N.gender_of_options opts)) expectation

let () =
  Table_test.run "new_game_steps"
    [
      gender_case "gender defaults to boy" [] "boy";
      gender_case "gender=boy" [ ("gender", "boy") ] "boy";
      gender_case "gender=girl" [ ("gender", "girl") ] "girl";
      name_step "the first keyboard is the player's" Keyboard ~keyboards_seen:0
        ~presets_picked:0 "player keyboard";
      name_step "a later keyboard is the rival's" Keyboard ~keyboards_seen:1
        ~presets_picked:0 "rival keyboard";
      name_step "the list after the player's keyboard" (Rival_list 0)
        ~keyboards_seen:1 ~presets_picked:0 "rival preset (row 0)";
      name_step "no list before the player's keyboard" (Rival_list 1)
        ~keyboards_seen:0 ~presets_picked:0 "none";
      name_step "the list after every try" (Rival_list 1) ~keyboards_seen:1
        ~presets_picked:N.rival_preset_tries "none";
      name_step "any other screen" Other ~keyboards_seen:1 ~presets_picked:0
        "none";
      presses "MID to FAST" speeds ~current:"MID" ~target:"FAST" "1 RIGHT";
      presses "FAST to FAST" speeds ~current:"FAST" ~target:"FAST" "0 RIGHT";
      presses "FAST wraps to MID" speeds ~current:"FAST" ~target:"MID" "2 RIGHT";
      presses "an unread value" speeds ~current:"" ~target:"FAST" "no presses";
      presses "ON to OFF" [ "ON"; "OFF" ] ~current:"ON" ~target:"OFF" "1 RIGHT";
    ]
