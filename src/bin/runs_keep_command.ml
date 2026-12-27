(* gamepilot runs keep RUN_DIR [--why TEXT]

   Pins a run in the kept folder ($GAMEPILOT_KEPT): its records and whatever
   of it is worth keeping are saved there, with a PIN file holding the reason
   (Run_record.Kept_files.pin). The runs cleanup never removes a kept folder
   that has one. The run's frames/ and wire log are not kept. *)

let ( let* ) = Result.bind
let usage = "  gamepilot runs keep RUN_DIR [--why TEXT]\n"
let default_why = "pinned by hand"

type flags = { run_dir : string option; why : string }

let rec parse f = function
  | [] -> Ok f
  | "--why" :: v :: rest -> parse { f with why = v } rest
  | a :: rest when f.run_dir = None && not (String.starts_with ~prefix:"-" a) ->
      parse { f with run_dir = Some a } rest
  | a :: _ -> Error ("unknown argument " ^ a)

let main args =
  let* f = parse { run_dir = None; why = default_why } args in
  let* run_dir = Option.to_result ~none:("usage:\n" ^ usage) f.run_dir in
  let kept_dir = Run_record.Kept_files.default_dir () in
  let* () = Run_record.Kept_files.pin ~kept_dir ~run_dir ~why:f.why in
  print_endline
    ("pinned: " ^ Filename.concat kept_dir (Filename.basename run_dir));
  Ok 0
