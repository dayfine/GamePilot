let no_talk_shows = "no_talk_shows"
let flags = [ no_talk_shows ]

let known flag =
  if List.mem flag flags then Ok ()
  else
    Error
      (Printf.sprintf "unknown skip_if flag %S (known: %s)" flag
         (String.concat ", " flags))

let first_error check items =
  List.fold_left (fun r x -> Result.bind r (fun () -> check x)) (Ok ()) items

let event_flags ~id (e : Sv_engine.Plan.event) =
  Result.map_error
    (fun why -> Printf.sprintf "%s event %s: %s" id e.id why)
    (first_error known e.skip_if)

let plan_flags (plan : Sv_engine.Plan.t) =
  first_error
    (event_flags ~id:plan.checkpoint.checkpoint_id)
    plan.checkpoint.events

let check plans = first_error plan_flags plans

let holds (s : Sv_walk.Walk_and_talk_steps.screen) flag =
  flag = no_talk_shows && s.overworld
  && s.dialog = Sv_readers.Dialog_box.No_dialog
