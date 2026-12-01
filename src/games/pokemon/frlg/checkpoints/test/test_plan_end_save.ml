(* Plan_file refuses a plan whose last event saves the game: the series runner
   saves after each pass (save-after-pass). A save mid-plan stays. *)

open Frlg_checkpoints

let plan events =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "p", "title": "A plan", "events": [%s]},
       "execution": {"menu": "full"}}|}
    events

let save id =
  Printf.sprintf
    {|{"id": "%s", "kind": "game_action", "action": "save_game", "args": {}}|}
    id

let deposit =
  {|{"id": "deposit", "kind": "game_action", "action": "pc_deposit",
     "args": {"species": ["abra"]}}|}

let decoded events () =
  match
    Plan_file.decode ~source:"p" (Yojson.Safe.from_string (plan events))
  with
  | Ok p -> Printf.sprintf "ok, %d events" (List.length p.checkpoint.events)
  | Error e -> "error: " ^ e

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "plan_end_save"
    [
      case "a save last is refused"
        (decoded (deposit ^ ", " ^ save "save"))
        "error: p: the last event \"save\" saves the game: the series runner \
         saves after a pass (save-after-pass), so drop it.";
      case "a save mid-plan stays"
        (decoded (save "save_before" ^ ", " ^ deposit))
        "ok, 2 events";
    ]
