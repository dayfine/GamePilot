module R = Console_claim.Claim_record

let daemon_command = "gamepilot_daemon"

let is_daemon command =
  Filename.remove_extension (Filename.basename command) = daemon_command

let to_end ~command_of (left : R.holder option) =
  match left with
  | Some { daemon = Some d; _ } -> (
      match command_of d.pid with
      | Some c when is_daemon c -> Some d.pid
      | Some _ | None -> None)
  | Some { daemon = None; _ } | None -> None

let end_left held =
  let left = Console_claim.Claim.left_behind held in
  Option.iter
    (fun pid ->
      Printf.printf "[Console] ending daemon PID %d, left by %s\n%!" pid
        (Option.fold ~none:"" ~some:(fun (h : R.holder) -> h.id) left);
      Console_stop.end_process pid)
    (to_end ~command_of:Open_files.command_of left)
