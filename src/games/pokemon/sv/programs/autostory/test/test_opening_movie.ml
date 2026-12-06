(* The SV opening movie (00.01) over a scripted Switch: the frames come from
   bedroom.probes.jsonl on a timeline, the game's other actions and its save
   are fakes that fail as unused unless a case gives its own save. *)

open OUnit2

let ok = function Ok v -> v | Error message -> assert_failure message
let id = "sv.bedroom.l_stick"
let template_hash = String.make 64 'a'
let plan_path = "../plans/00.01-opening-movie.plan.json"
let frames = ok (Wire.read_image_probes "bedroom.probes.jsonl")

let backend width height : Wire.backend =
  {
    kind = "switch";
    game_code = "";
    frame_rate = 60.;
    width;
    height;
    game_width = 1920;
    game_height = 1080;
    viewport = { x = 0.; y = 0.; w = 1.; h = 1. };
  }

let measurement height seq (name, t_ms) : Wire.frame =
  let file = Printf.sprintf "%s-%d.png" name height in
  { seq; t_ms; probes = List.assoc file frames }

let check_probe height (p : Wire.probe_spec) =
  assert_equal id p.id;
  assert_equal "core.find@1" p.kind;
  assert_equal Wire.Every p.delivery;
  assert_equal (Some template_hash) p.template;
  assert_equal Wire.{ x = 0.435; y = 0.912; w = 0.046; h = 0.047 } p.box;
  let find = Option.get p.find in
  assert_equal
    [ Wire.Blob_find.{ low = (128, 128, 128); high = (255, 255, 255) } ]
    find.filters;
  assert_equal (if height = 1080 then 50. else 112.5) find.min_area

let check_mash commands =
  assert_equal 3750 (List.length commands);
  assert_bool "every A held for 40 ms, released for 24 ms"
    (List.for_all
       (( = ) (Wire.press ~hold_ms:40 ~cooldown_ms:24 [ Wire.A ]))
       commands)

type action =
  | Upload
  | Subscribe
  | Mash
  | Release_probe
  | Move of Wire.command list

(* Interpret the production effects. The race sees the supplied probe frames
   in order, just as the live handler would. Nothing opens a connection. *)
let scripted (backend : Wire.backend) timeline after_stand body =
  let actions = ref [] and stopped_at = ref None in
  let note a = actions := a :: !actions in
  let frames = List.mapi (measurement backend.height) timeline in
  let after_stand = List.mapi (measurement backend.height) after_stand in
  let done_ : Wire.batch_done =
    { batch_id = "script"; seq = 1; t_ms = 240000. }
  in
  let open Effect.Deep in
  let result =
    try_with body ()
      {
        effc =
          (fun (type a) (eff : a Effect.t) ->
            let answer (f : unit -> a) =
              Some (fun (k : (a, _) continuation) -> continue k (f ()))
            in
            match eff with
            | Effects.Upload_template bytes ->
                answer (fun () ->
                    assert_equal "test glyph bytes" bytes;
                    note Upload;
                    template_hash)
            | Effects.Subscribe [ p ] ->
                answer (fun () ->
                    check_probe backend.height p;
                    note Subscribe;
                    [ p.id ])
            | Effects.Unsubscribe ids ->
                answer (fun () ->
                    assert_equal [ id ] ids;
                    note Release_probe;
                    ids)
            | Effects.Race (commands, stop) ->
                answer (fun () ->
                    check_mash commands;
                    note Mash;
                    match List.find_opt stop frames with
                    | None -> Effects.Finished done_
                    | Some frame ->
                        stopped_at := Some frame.t_ms;
                        Effects.Stopped frame)
            | Effects.Await (gone, timeout_ms) ->
                answer (fun () ->
                    assert_equal 3000 timeout_ms;
                    assert_bool "missing measurement cannot confirm standing"
                      (not (gone Wire.{ seq = 0; t_ms = 0.; probes = [] }));
                    match List.find_opt gone after_stand with
                    | Some m -> Effects.Holds m
                    | None -> Effects.Timeout)
            | Effects.Submit commands ->
                answer (fun () ->
                    note (Move commands);
                    done_)
            | Effects.Now -> answer (fun () -> 0.)
            | _ -> None);
      }
  in
  (result, List.rev !actions, !stopped_at)

let unused_save () = Error (Engine_run.Failure.cause "save" "unused")

let run ?(after_stand = []) ?save_end ?(save = unused_save) backend timeline =
  let plan = ok (Sv_engine.Plan_decode.load plan_path) in
  scripted backend timeline after_stand (fun () ->
      Sv_autostory.Story_checkpoint.run ?save_end ~log:ignore ~backend
        ~l_stick_png:"test glyph bytes" ~options:Run_options.none
        ~new_game:(fun _ ->
          Error (Engine_run.Failure.cause "new_game" "unused"))
        ~change_settings:(fun () ->
          Error (Engine_run.Failure.cause "change_settings" "unused"))
        ~map_tutorial:(fun () ->
          Error (Engine_run.Failure.cause "map_tutorial" "unused"))
        ~pick_starter:(fun () ->
          Error (Engine_run.Failure.cause "pick_starter" "unused"))
        ~walk_and_talk:(fun _ ->
          Error (Engine_run.Failure.cause "walk_and_talk" "unused"))
        ~save plan.checkpoint)

let move x y hold_ms cooldown_ms =
  Wire.press ~left_stick:(ok (Wire.stick x y)) ~hold_ms ~cooldown_ms []

let complete backend _ =
  let timeline =
    [
      ("movie", 0.);
      ("stick", 100.);
      ("movie", 340.);
      ("stick", 350.);
      ("stick", 599.);
      ("stick", 600.);
    ]
  in
  let result, actions, stopped =
    run ~after_stand:[ ("movie", 9000.); ("movie", 9250.) ] backend timeline
  in
  assert_equal (Ok ()) result;
  assert_equal (Some 600.) stopped;
  assert_equal
    [
      Upload;
      Subscribe;
      Mash;
      Release_probe;
      Move [ move 0. (-1.) 3000 5000 ];
      Subscribe;
      Release_probe;
      Move [ move (-1.) 0. 6000 1000 ];
    ]
    actions

(* With save_end, the game's save runs once the opening has passed, after
   its last move; a failing one fails the checkpoint at "save". *)
let complete_timeline =
  [
    ("movie", 0.);
    ("stick", 100.);
    ("movie", 340.);
    ("stick", 350.);
    ("stick", 599.);
    ("stick", 600.);
  ]

(* Re-declared so [ppx_test_matcher] derives [match_cause]. *)
type cause = Engine_run.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher]

(* The opening run to its end with save_end, [save] the game's save. *)
let run_to_end ~save =
  let result, _, _ =
    run
      ~after_stand:[ ("movie", 9000.); ("movie", 9250.) ]
      ~save_end:true ~save (backend 1280 720) complete_timeline
  in
  result

let counting_save () =
  let saves = ref 0 in
  ((fun () -> Ok (incr saves)), saves)

let saved_end_passes _ =
  let save, _ = counting_save () in
  Matchers.assert_that (run_to_end ~save) Matchers.is_ok

let saves_end_once _ =
  let save, saves = counting_save () in
  ignore (run_to_end ~save);
  Matchers.(assert_that !saves (equal_to ~printer:string_of_int 1))

let failed_end_save_at_save _ =
  Matchers.(
    assert_that
      (run_to_end ~save:unused_save)
      (is_error_and_holds
         (field
            (fun (f : Sv_engine.Failure.t) -> f.event_id)
            (equal_to ~printer:Fun.id "save"))))

let failed_end_save_cause _ =
  Matchers.(
    assert_that
      (run_to_end ~save:unused_save)
      (is_error_and_holds
         (field
            (fun (f : Sv_engine.Failure.t) -> f.reason)
            (matching
               (function Sv_engine.Failure.Handler c -> Some c | _ -> None)
               (match_cause
                  ~code:(equal_to ~printer:Fun.id "save_failed")
                  ~detail:(equal_to ~printer:Fun.id "save: unused")
                  ~repeats:(equal_to ~printer:string_of_bool false))))))

let missed backend _ =
  let timeline =
    [
      ("movie", 0.);
      ("other", 100.);
      ("other", 500.);
      ("edge", 600.);
      ("edge", 900.);
      ("stick", 1000.);
      ("movie", 1200.);
    ]
  in
  let result, actions, stopped = run backend timeline in
  assert_equal None stopped;
  assert_equal [ Upload; Subscribe; Mash; Release_probe ] actions;
  match result with
  | Error failure ->
      assert_equal "opening_movie" failure.event_id;
      assert_equal "opening_movie: prompt did not appear within 240000 ms"
        (Sv_engine.Failure.reason_to_string failure.reason)
  | Ok () -> assert_failure "walked without the bedroom prompt"

let still_seated _ =
  let result, actions, _ =
    run (backend 1920 1080)
      [ ("stick", 0.); ("stick", 250.) ]
      ~after_stand:[ ("stick", 9000.); ("stick", 9250.) ]
  in
  assert_bool "checkpoint fails while the prompt remains"
    (Result.is_error result);
  assert_equal
    [
      Upload;
      Subscribe;
      Mash;
      Release_probe;
      Move [ move 0. (-1.) 3000 5000 ];
      Subscribe;
      Release_probe;
    ]
    actions

let invalid_duration _ =
  List.iter
    (fun duration_ms ->
      assert_bool "invalid duration returned before any input"
        (Result.is_error
           (Sv_actions.Advance_to_prompt.mash Wire.A ~duration_ms
              ~stop:(fun _ -> false))))
    [ 0; -1000 ]

let () =
  run_test_tt_main
    ("opening movie"
    >::: [
           "invalid mash duration" >:: invalid_duration;
           "with save_end, a passing opening passes" >:: saved_end_passes;
           "with save_end, a passing opening saves once" >:: saves_end_once;
           "a failed end save fails at save" >:: failed_end_save_at_save;
           "a failed end save's cause is save_failed" >:: failed_end_save_cause;
           "failed stand stops before walking left" >:: still_seated;
           "1080p prompt and controls" >:: complete (backend 1920 1080);
           "720p prompt and controls" >:: complete (backend 1280 720);
           "1080p wrong, clipped and flickering glyph"
           >:: missed (backend 1920 1080);
           "720p wrong, clipped and flickering glyph"
           >:: missed (backend 1280 720);
         ])
