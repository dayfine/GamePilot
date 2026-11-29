(* Scripted runs of the run-time eye cut (Eye_template_capture, #423): a fake
   daemon feeds 30 fps frames of a drawn eye in the gray-pixel probe; the
   program watches until two blinks, cuts the template, uploads it as a PNG and
   searches a box around it. The cut target is kept: asking again watches
   nothing. Frames without blinks stop with a message saying so. *)

open OUnit2
open Matchers
open Bdsp_static_rng
module ETC = Eye_template_capture

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let eye_box : Wire.box = { x = 0.493; y = 0.672; w = 0.030; h = 0.044 }
let width = 88
let height = 86
let eye_x = 44
let eye_y = 50
let frame_ms = 1000. /. 30.

(* Skin with a fixed speckle, and an eye: a dark iris with a highlight inside
   a white rim, or, shut, skin with a dark lid line. *)
let pixel ~shut x y =
  let skin = 170 + (((x * 7) + (y * 13)) mod 17) in
  let dx = float_of_int (x - eye_x) /. 7.
  and dy = float_of_int (y - eye_y) /. 9. in
  let r = (dx *. dx) +. (dy *. dy) in
  if r > 1. then skin
  else if shut then if abs (y - eye_y - 3) <= 1 then 60 else skin
  else if r < 0.15 then 235
  else if r < 0.7 then 50
  else 220

let image ~shut =
  String.init (width * height) (fun p ->
      Char.chr (pixel ~shut (p mod width) (p / width)))

let open_eye = image ~shut:false
let shut_eye = image ~shut:true

type fake = {
  mutable t : float;
  mutable seq : int;
  mutable subscribed : Wire.probe_spec list;
  mutable specs : Wire.probe_spec list;  (** every probe ever subscribed *)
  mutable unsubscribed : string list;
  mutable uploads : string list;
  mutable awaits : int;
}

(* Frame [seq]'s probes: whatever gray-pixel probe is subscribed sees the eye,
   shut for four frames from each blink. *)
let frame fake ~blinks : Wire.frame =
  let shut = List.exists (fun b -> fake.seq >= b && fake.seq < b + 4) blinks in
  let probes =
    List.map
      (fun (p : Wire.probe_spec) ->
        ( p.id,
          Wire.Gray_pixels
            { width; height; pixels = (if shut then shut_eye else open_eye) } ))
      fake.subscribed
  in
  { seq = fake.seq; t_ms = fake.t; probes }

let rec feed fake ~blinks ~until pred =
  fake.seq <- fake.seq + 1;
  fake.t <- float_of_int fake.seq *. frame_ms;
  let m = frame fake ~blinks in
  if fake.seq > until then Effects.Timeout
  else if pred m then Effects.Holds m
  else feed fake ~blinks ~until pred

let run ?(until = 3000) ~blinks f =
  let fake =
    {
      t = 0.;
      seq = 0;
      subscribed = [];
      specs = [];
      unsubscribed = [];
      uploads = [];
      awaits = 0;
    }
  in
  let result =
    Effect.Deep.match_with f ()
      {
        retc = Fun.id;
        exnc = raise;
        effc =
          (fun (type a) (eff : a Effect.t) ->
            let reply (v : a) =
              Some
                (fun (k : (a, _) Effect.Deep.continuation) ->
                  Effect.Deep.continue k v)
            in
            match eff with
            | Effects.Subscribe specs ->
                fake.subscribed <- fake.subscribed @ specs;
                fake.specs <- fake.specs @ specs;
                reply (List.map (fun (p : Wire.probe_spec) -> p.id) specs)
            | Effects.Unsubscribe ids ->
                fake.unsubscribed <- fake.unsubscribed @ ids;
                fake.subscribed <-
                  List.filter
                    (fun (p : Wire.probe_spec) -> not (List.mem p.id ids))
                    fake.subscribed;
                reply ids
            | Effects.Await (pred, _) ->
                fake.awaits <- fake.awaits + 1;
                reply (feed fake ~blinks ~until pred)
            | Effects.Now -> reply fake.t
            | Effects.Renew_lease _ -> reply ()
            | Effects.Show_log _ -> reply ()
            | Effects.Upload_template png ->
                fake.uploads <- fake.uploads @ [ png ];
                reply (Printf.sprintf "hash-%d" (List.length fake.uploads))
            | _ -> None);
      }
  in
  (result, fake)

let be32 s pos = Int32.to_int (String.get_int32_be s pos)

(* Two blinks three ticks (3.05 s) apart. *)
let blinks = [ 45; 137 ]

let test_cut_then_search _ =
  let eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_player" ~place:ETC.Pedestal
      eye_box
  in
  let (first, second), fake =
    run ~blinks (fun () -> (ETC.target eye, ETC.target eye))
  in
  let target = match first with Ok t -> t | Error e -> assert_failure e in
  assert_that second (is_ok_and_holds (equal_to target));
  (* One capture, one upload: the second ask kept the cut. *)
  assert_that fake.unsubscribed (equal_to [ "bdsp_eye_player.capture" ]);
  assert_that (List.length fake.uploads) (equal_to 1);
  let png = List.hd fake.uploads in
  assert_that (String.sub png 1 3) (equal_to "PNG");
  assert_that
    (be32 png 16, be32 png 20)
    (pair (ge (module Int_ord) 18) (ge (module Int_ord) 20));
  assert_that target.template (equal_to "hash-1");
  assert_that target.id (equal_to "bdsp_eye_player");
  (* The search box holds the eye's centre. *)
  let capture = ETC.capture_box eye_box in
  let cx = capture.x +. (float_of_int eye_x *. capture.w /. float_of_int width)
  and cy =
    capture.y +. (float_of_int eye_y *. capture.h /. float_of_int height)
  in
  let b = target.box in
  assert_that
    (b.x < cx && cx < b.x +. b.w && b.y < cy && cy < b.y +. b.h)
    (equal_to ~msg:"search box holds the eye" true);
  (* It stopped watching after the second blink's chunk, not at a minute. *)
  assert_that fake.t (lt (module Float_ord) 20_000.)

let test_watches_the_capture_box _ =
  let eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_chamber" ~place:ETC.Chamber
      eye_box
  in
  let _, fake = run ~blinks (fun () -> ETC.target eye) in
  assert_that fake.specs
    (elements_are
       [
         all_of
           [
             field
               (fun (p : Wire.probe_spec) -> p.id)
               (equal_to "bdsp_eye_chamber.capture");
             field
               (fun (p : Wire.probe_spec) -> p.kind)
               (equal_to "core.gray_pixels@1");
             field
               (fun (p : Wire.probe_spec) -> p.delivery)
               (equal_to Wire.Every);
             field
               (fun (p : Wire.probe_spec) -> Some p.box)
               (equal_to
                  (Switch.Picture_box.clipped ~picture (ETC.capture_box eye_box)));
           ];
       ])

let test_no_blinks_stops _ =
  let eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_player" ~place:ETC.Pedestal
      eye_box
  in
  let result, fake = run ~blinks:[] (fun () -> ETC.target eye) in
  assert_that result
    (is_error_and_holds
       (all_of
          [
            contains_substring "could not cut the pedestal eye template";
            contains_substring "saw 0 blink";
            contains_substring "GAMEPILOT_BDSP_PLAYER_EYE_PNG";
          ]));
  assert_that fake.uploads is_empty;
  (* A minute of frames, then it gave up. *)
  assert_that fake.t (ge (module Float_ord) 60_000.)

let test_given _ =
  let target : Bdsp_readers.Eye_blink_reader.target =
    { id = "bdsp_eye_player"; box = eye_box; template = "given" }
  in
  let result, fake = run ~blinks (fun () -> ETC.target (ETC.given target)) in
  assert_that result (is_ok_and_holds (equal_to target));
  assert_that fake.awaits (equal_to 0)

let () =
  run_test_tt_main
    ("eye_template_capture"
    >::: [
           "cut then search" >:: test_cut_then_search;
           "watches the capture box" >:: test_watches_the_capture_box;
           "no blinks stops" >:: test_no_blinks_stops;
           "given template" >:: test_given;
         ])
