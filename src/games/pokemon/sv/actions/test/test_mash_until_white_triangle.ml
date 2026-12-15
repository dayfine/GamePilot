(* Sv_actions.Mash_until_white_triangle: the mash stops once the triangle has
   held 250 ms; a triangle that flashes for one frame does not stop it; a mash
   that runs out with no triangle fails with the cause "white_triangle". The
   triangle's probe is subscribed around the mash with the uploaded template,
   and the mash is the planned button for the planned time.

   Fakes: [scripted] handles the effects. Its race feeds [frames] (one per
   100 ms) to the stop watcher in order, as the live handler would, and
   records the probes, the template and the mash. Each frame is a made-up
   [core.find@1] result: the triangle's blob (the template's size and fill, a
   score of 6) or none. *)

open OUnit2
open Matchers
module M = Sv_actions.Mash_until_white_triangle

let triangle : Wire.Blob_find.blob =
  {
    filter = 0;
    x = 1822.;
    y = 36.;
    w = 15.;
    h = 16.;
    fill = 0.58;
    stray = None;
    score = Some 6.;
    overlap = None;
    ground = None;
  }

let frame i shows : Effects.measurements =
  {
    seq = i;
    t_ms = float_of_int i *. 100.;
    probes =
      [
        ( "sv.white_triangle",
          Wire.Find { blobs = (if shows then [ triangle ] else []) } );
      ];
  }

type seen = {
  mutable uploaded : string list;
  mutable subscribed : string list;
  mutable released : string list;
  mutable mashes : Wire.command list list;
  mutable stopped_at : float option;
}

let scripted shows f =
  let seen =
    {
      uploaded = [];
      subscribed = [];
      released = [];
      mashes = [];
      stopped_at = None;
    }
  in
  let frames = List.mapi frame shows in
  let done_ : Wire.batch_done = { batch_id = "mash"; seq = 1; t_ms = 0. } in
  let open Effect.Deep in
  let result =
    try_with f ()
      {
        effc =
          (fun (type a) (eff : a Effect.t) ->
            let answer (g : unit -> a) =
              Some (fun (k : (a, _) continuation) -> continue k (g ()))
            in
            match eff with
            | Effects.Upload_template png ->
                answer (fun () ->
                    seen.uploaded <- png :: seen.uploaded;
                    "triangle-hash")
            | Effects.Subscribe probes ->
                answer (fun () ->
                    let ids =
                      List.map (fun (p : Wire.probe_spec) -> p.id) probes
                    in
                    seen.subscribed <- seen.subscribed @ ids;
                    ids)
            | Effects.Unsubscribe ids ->
                answer (fun () ->
                    seen.released <- seen.released @ ids;
                    ids)
            | Effects.Race (commands, stop) ->
                answer (fun () ->
                    seen.mashes <- seen.mashes @ [ commands ];
                    match List.find_opt stop frames with
                    | None -> Effects.Finished done_
                    | Some m ->
                        seen.stopped_at <- Some m.t_ms;
                        Effects.Stopped m)
            | Effects.Now -> answer (fun () -> 0.)
            | _ -> None);
      }
  in
  (result, seen)

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let run ?(button = Wire.B) ?(limit_ms = 100_000) shows =
  let result, seen =
    scripted shows (fun () ->
        M.run ~picture ~template_png:"triangle png" ~button ~limit_ms)
  in
  (Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code) result, seen)

let test_stops_once_held _ =
  let result, seen = run [ false; false; true; true; true; true; true ] in
  assert_that result (is_ok_and_holds (equal_to ()));
  (* First seen at 200 ms, held from 450 ms: the frame at 500 ms. *)
  assert_that seen.stopped_at (is_some_and (float_equal 500.))

let test_one_frame_flash_does_not_stop _ =
  let result, seen = run [ true; false; true; false; true; false ] in
  assert_that result (is_error_and_holds (equal_to "white_triangle"));
  assert_that seen.stopped_at is_none

let test_fails_when_the_mash_runs_out _ =
  let result, _ = run [ false; false; false ] in
  assert_that result (is_error_and_holds (equal_to "white_triangle"))

let test_probe_held_around_the_mash _ =
  let _, seen = run [ true; true; true; true ] in
  assert_that seen.uploaded (equal_to [ "triangle png" ]);
  assert_that seen.subscribed (equal_to [ "sv.white_triangle" ]);
  assert_that seen.released (equal_to [ "sv.white_triangle" ])

let test_mashes_the_planned_button _ =
  let _, seen =
    run ~button:Wire.A ~limit_ms:200_000 [ true; true; true; true ]
  in
  assert_that seen.mashes
    (equal_to [ Switch.Switch_presses.mash_presses Wire.A 200_000 ])

let () =
  run_test_tt_main
    ("Mash_until_white_triangle"
    >::: [
           "stops once held 250 ms" >:: test_stops_once_held;
           "a one-frame flash does not stop it"
           >:: test_one_frame_flash_does_not_stop;
           "fails when the mash runs out" >:: test_fails_when_the_mash_runs_out;
           "the probe is held around the mash"
           >:: test_probe_held_around_the_mash;
           "mashes the planned button" >:: test_mashes_the_planned_button;
         ])
