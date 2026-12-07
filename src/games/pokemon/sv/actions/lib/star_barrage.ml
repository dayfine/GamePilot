module Step = Sv_rules.Barrage_step

type game_steps = {
  minimap_shown : unit -> bool;
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
  walk_forward : hold_ms:int -> unit;
  lets_go : unit -> unit;
  wait_ms : int -> unit;
  log : string -> unit;
}

let ( let* ) = Result.bind
let log steps line = steps.log ("SV star barrage: " ^ line)

(* Where this differs from the fork: the fork runs the script under a
   no-minimap watcher that stops it at any moment; this checks the minimap
   before each step and every second of the last wait. The fork's watch for
   the minimap gone holds 250 ms; here three reads 250 ms apart. A camera turn
   that fails with the minimap gone ends the barrage, as the fork's catch
   around its last turns does. *)
let gone_reads = 3
let gone_gap_ms = 250

let minimap_gone steps =
  let rec check n =
    if steps.minimap_shown () then false
    else if n <= 1 then true
    else (
      steps.wait_ms gone_gap_ms;
      check (n - 1))
  in
  check gone_reads

type progress = Playing | Won

let won steps why =
  log steps (Printf.sprintf "the minimap is gone (%s): the barrage is won." why);
  Ok Won

let play_step steps ~lets_go_wait_ms = function
  | Step.Hold ms ->
      steps.walk_forward ~hold_ms:ms;
      Ok Playing
  | Step.Face heading_deg -> (
      match steps.face ~heading_deg with
      | Ok () -> Ok Playing
      | Error _ when minimap_gone steps -> won steps "a camera turn"
      | Error e -> Error e)
  | Step.Lets_go ->
      steps.lets_go ();
      steps.wait_ms lets_go_wait_ms;
      Ok Playing

let next steps ~lets_go_wait_ms progress step =
  let* progress = progress in
  match progress with
  | Won -> Ok Won
  | Playing when minimap_gone steps ->
      won steps ("before " ^ Step.to_string step)
  | Playing -> play_step steps ~lets_go_wait_ms step

let second_ms = 1000

let rec last_wait steps ~left_ms =
  if minimap_gone steps then Result.map ignore (won steps "the last wait")
  else if left_ms <= 0 then
    Error
      (Engine_run.Failure.cause "star_barrage_not_won"
         "SV star barrage: the script and its last wait ended with the minimap \
          still up. Reload the save made at the checkpoint's start and run it \
          again.")
  else (
    steps.wait_ms second_ms;
    last_wait steps ~left_ms:(left_ms - second_ms))

(* The barrage starts when its minimap shows: the mash before it can stop on a
   moment of overworld between the gate's talk and its cutscene, whose
   minimap-less frames would read as the barrage already won. Not in the fork,
   whose clear_dialog runs through the cutscene. *)
let start_limit_ms = 60_000

let rec wait_for_start steps ~left_ms =
  if steps.minimap_shown () then Ok ()
  else if left_ms <= 0 then
    Error
      (Engine_run.Failure.cause "star_barrage_not_started"
         "SV star barrage: no minimap within 60 s of the barrage's start.")
  else (
    steps.wait_ms second_ms;
    wait_for_start steps ~left_ms:(left_ms - second_ms))

let run steps ~steps:script ~lets_go_wait_ms ~end_wait_ms =
  log steps (Printf.sprintf "%d steps." (List.length script));
  let* () = wait_for_start steps ~left_ms:start_limit_ms in
  let* progress =
    List.fold_left (next steps ~lets_go_wait_ms) (Ok Playing) script
  in
  match progress with
  | Won -> Ok ()
  | Playing -> last_wait steps ~left_ms:end_wait_ms

module Input = Story_input

(* The fork's barrage timings (checkpoint 33,
   PokemonSV_AutoStory_Segment_15.cpp). *)
let walk_release_ms = 800
let lets_go_press : Input.press_timing = { hold = 160; release = 160 }

let story_game_steps ~submit ~minimap_shown ~face ~log =
  {
    minimap_shown;
    face;
    walk_forward =
      (fun ~hold_ms ->
        Input.stick_with submit (0., 1.) ~hold_ms ~release_ms:walk_release_ms);
    lets_go = (fun () -> Input.press_with lets_go_press submit Wire.R);
    wait_ms = Input.wait submit;
    log;
  }
