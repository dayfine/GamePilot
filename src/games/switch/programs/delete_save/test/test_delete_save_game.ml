(* Delete_save_game: plan validation on the shipped 01-delete-save.plan.json
   and runner outcomes for Deleted, Not_in_list, and Error using
   fake_game_steps (a stub returning a fixed outcome and recording log lines). *)

module G = Switch_delete_save.Delete_save_game

let case name input expectation = { Table_test.name; input; expectation }

let run_with outcome () =
  let logs = ref [] in
  let fake_game_steps : G.game_steps =
    { delete = (fun () -> outcome); log = (fun s -> logs := !logs @ [ s ]) }
  in
  match G.run fake_game_steps with
  | Ok () -> "ok: " ^ String.concat " | " !logs
  | Error (code, detail) -> Printf.sprintf "error(%s): %s" code detail

let () =
  Table_test.run "delete_save_game"
    [
      case "shipped plan loads and validates"
        (fun () ->
          match G.load_plan "../plans/01-delete-save.plan.json" with
          | Ok p -> p.checkpoint_id
          | Error e -> "error: " ^ e)
        "01-delete-save";
      case "Deleted outcome passes"
        (run_with (Ok Switch.Delete_save.Deleted))
        "ok: Save data deleted; on Switch HOME.";
      case "Not_in_list outcome passes"
        (run_with (Ok Switch.Delete_save.Not_in_list))
        "ok: No save data listed for this game; on Switch HOME.";
      case "Error fails with delete_save_failed"
        (run_with (Error "caution stayed greyed"))
        "error(delete_save_failed): caution stayed greyed";
    ]
