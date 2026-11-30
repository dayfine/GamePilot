(* Scripted runs of the run-time eye cut (Eye_template_capture, #423): a fake
   daemon feeds 30 fps frames of the one large capture box, two drawn eyes in
   it, in the gray-pixel probe; the program watches until two blinks, finds
   them, cuts the template, uploads it as a PNG and searches a small box
   around it. The cut target is kept: asking again watches nothing. Frames
   without blinks stop with a message saying so. A given template is located
   in the same box by the daemon's NCC and tracked around its best placement.

   The capture box is checked against where console A's eye sat in every room
   (wire logs of 2026-11-27 and 11-29): it holds every logged placement, and
   the track box made from each run's first placement holds the rest. The
   hand-cut Soul room template is found in it on run frames of the usual
   pedestal spot and of a save one tile further south (eye_box/). *)

open OUnit2
open Matchers
open Bdsp_static_rng
module ETC = Eye_template_capture

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

(* The capture box's pixels at 1080p, and the player's eyes in it: 35 pixels
   apart, as console A's. *)
let width = 192
let height = 281
let eye_x = 120
let eye_y = 200
let eye_apart = 35
let frame_ms = 1000. /. 30.

(* Skin with a fixed speckle, and an eye: a dark iris with a highlight inside
   a white rim, or, shut, skin with a dark lid line. *)
let eye_pixel ~shut ~skin ~cx x y =
  let dx = float_of_int (x - cx) /. 7.
  and dy = float_of_int (y - eye_y) /. 9. in
  let r = (dx *. dx) +. (dy *. dy) in
  if r > 1. then None
  else if shut then Some (if abs (y - eye_y - 3) <= 1 then 60 else skin)
  else if r < 0.15 then Some 235
  else if r < 0.7 then Some 50
  else Some 220

let pixel ~shut x y =
  let skin = 170 + (((x * 7) + (y * 13)) mod 17) in
  match eye_pixel ~shut ~skin ~cx:eye_x x y with
  | Some v -> v
  | None ->
      Option.value ~default:skin
        (eye_pixel ~shut ~skin ~cx:(eye_x - eye_apart) x y)

let image ~shut =
  String.init (width * height) (fun p ->
      Char.chr (pixel ~shut (p mod width) (p / width)))

let open_eye = image ~shut:false
let shut_eye = image ~shut:true

(* What the fake's NCC finds for a given template: its score and corner, of
   the picture. *)
let ncc_found = ref (0.95, 0.5, 0.68)

(* Before this time the NCC finds only something else, scoring 0.5. *)
let found_from_ms = ref 0.

(* A minute of blinkless frames of the whole box would take the test as long
   to work through: that one sends a small corner of the skin instead. *)
let small = ref false
let small_side = 16
let skin_corner = String.sub open_eye 0 (small_side * small_side)

type fake = {
  mutable t : float;
  mutable seq : int;
  mutable subscribed : Wire.probe_spec list;
  mutable specs : Wire.probe_spec list;  (** every probe ever subscribed *)
  mutable unsubscribed : string list;
  mutable uploads : string list;
  mutable awaits : int;
}

(* Frame [seq]'s probes: whatever gray-pixel probe is subscribed sees the
   eyes, shut for four frames from each blink; an NCC probe finds
   [ncc_found]. *)
let frame fake ~blinks : Wire.frame =
  let shut = List.exists (fun b -> fake.seq >= b && fake.seq < b + 4) blinks in
  let result (p : Wire.probe_spec) =
    if p.kind = "core.template_ncc@1" then
      let score, x, y =
        if fake.t < !found_from_ms then (0.5, 0.47, 0.6) else !ncc_found
      in
      Wire.Template_ncc { score; x; y }
    else if !small then
      Wire.Gray_pixels
        { width = small_side; height = small_side; pixels = skin_corner }
    else
      Wire.Gray_pixels
        { width; height; pixels = (if shut then shut_eye else open_eye) }
  in
  let probes =
    List.map (fun (p : Wire.probe_spec) -> (p.id, result p)) fake.subscribed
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
  (* The search box holds one eye's centre and is a few times its size, not
     the capture's: it tracks one eye. *)
  let capture = ETC.capture_box in
  let holds cx =
    let cx = capture.x +. (float_of_int cx *. capture.w /. float_of_int width)
    and cy =
      capture.y +. (float_of_int eye_y *. capture.h /. float_of_int height)
    in
    let b = target.box in
    b.x < cx && cx < b.x +. b.w && b.y < cy && cy < b.y +. b.h
  in
  assert_that
    (holds eye_x <> holds (eye_x - eye_apart))
    (equal_to ~msg:"search box holds one eye" true);
  assert_that target.box.w (lt (module Float_ord) (capture.w /. 2.));
  (* It stopped watching after the second blink's chunk, not at a minute. *)
  assert_that fake.t (lt (module Float_ord) 20_000.)

let test_watches_the_capture_box _ =
  let eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_chamber" ~place:ETC.Chamber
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
               (equal_to (Switch.Picture_box.clipped ~picture ETC.capture_box));
           ];
       ])

let test_no_blinks_stops _ =
  let eye =
    ETC.cut_on_first_use ~picture ~id:"bdsp_eye_player" ~place:ETC.Pedestal
  in
  small := true;
  let result, fake = run ~blinks:[] (fun () -> ETC.target eye) in
  small := false;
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

(* An 18x20 PNG's first bytes: the signature and the IHDR's size. *)
let given_png =
  let b = Bytes.make 33 '\000' in
  Bytes.blit_string "\137PNG\r\n\026\n" 0 b 0 8;
  Bytes.set_int32_be b 16 18l;
  Bytes.set_int32_be b 20 20l;
  Bytes.to_string b

let given () =
  ETC.given_on_first_use ~picture ~id:"bdsp_eye_player" ~place:ETC.Pedestal
    given_png

let test_given _ =
  ncc_found := (0.95, 0.5, 0.68);
  let eye = given () in
  let (first, second), fake =
    run ~blinks (fun () -> (ETC.target eye, ETC.target eye))
  in
  let target = match first with Ok t -> t | Error e -> assert_failure e in
  assert_that second (is_ok_and_holds (equal_to target));
  assert_that fake.uploads (equal_to [ given_png ]);
  assert_that target.template (equal_to "hash-1");
  (* Searched for in the capture box, then a second of frames, no more. *)
  assert_that
    (List.map (fun (p : Wire.probe_spec) -> (p.kind, Some p.box)) fake.specs)
    (equal_to
       (List.map
          (fun kind ->
            (kind, Switch.Picture_box.clipped ~picture ETC.capture_box))
          [ "core.gray_pixels@1"; "core.template_ncc@1" ]));
  assert_that fake.t (lt (module Float_ord) 2_000.);
  (* The track box: the 18x20 placement at (960, 734), 12 pixels around. *)
  let px = 1. /. 1920. and py = ETC.capture_box.h /. float_of_int height in
  let b = target.box in
  assert_that (b.x, b.y, b.w, b.h)
    (all_of
       [
         field
           (fun (x, _, _, _) -> x)
           (float_equal ~epsilon:1e-6 (0.5 -. (12. *. px)));
         field (fun (_, _, w, _) -> w) (float_equal ~epsilon:1e-6 (42. *. px));
         field (fun (_, _, _, h) -> h) (float_equal ~epsilon:1e-6 (44. *. py));
         field
           (fun (_, y, _, _) -> y)
           (float_equal ~epsilon:2e-3 (0.68 -. (12. *. py)));
       ])

(* Never found: it searches 15 seconds of frames, not a second and not the
   seed search's ten minutes, and says where to look. *)
let test_given_not_found _ =
  ncc_found := (0.5, 0.5, 0.68);
  let result, fake = run ~blinks (fun () -> ETC.target (given ())) in
  ncc_found := (0.95, 0.5, 0.68);
  assert_that result
    (is_error_and_holds
       (all_of
          [
            contains_substring "pedestal eye not found in the capture box";
            contains_substring "scores at most 0.500";
            contains_substring "is the player at the tablet facing south?";
          ]));
  assert_that fake.t (is_between (module Float_ord) ~low:15_000. ~high:16_000.)

(* Found late, after a few seconds under the score (a dialog still opening):
   located, not refused. *)
let test_given_found_late _ =
  ncc_found := (0.95, 0.5, 0.68);
  found_from_ms := 4_000.;
  let result, fake = run ~blinks (fun () -> ETC.target (given ())) in
  found_from_ms := 0.;
  assert_that result
    (is_ok_and_holds
       (field
          (fun (t : Bdsp_readers.Eye_blink_reader.target) -> t.box.x)
          (float_equal ~epsilon:1e-6 (0.5 -. (12. /. 1920.)))));
  assert_that fake.t (is_between (module Float_ord) ~low:4_000. ~high:5_000.)

(* Console A's eye in every room: each run's template top-left corners at
   1080p while it scored 0.8 or more, as (first, x range, y range), from the
   wire logs' core.template_ncc@1 results; the hand-cut templates were 18 wide
   and 20 tall (30 in the Soul chamber). *)
type logged = {
  room : string;
  first : int * int;
  xs : int * int;
  ys : int * int;
  tall : int;
}

let logged =
  [
    (* Groudon, 2026-11-27-01-static-rng-testing-8 .. 22 *)
    {
      room = "Groudon pedestal";
      first = (964, 740);
      xs = (961, 967);
      ys = (740, 744);
      tall = 20;
    };
    {
      room = "Groudon pedestal";
      first = (962, 741);
      xs = (961, 966);
      ys = (740, 744);
      tall = 20;
    };
    {
      room = "Groudon chamber";
      first = (966, 737);
      xs = (961, 967);
      ys = (734, 737);
      tall = 20;
    };
    {
      room = "Groudon chamber";
      first = (961, 737);
      xs = (961, 967);
      ys = (734, 737);
      tall = 20;
    };
    {
      room = "Groudon chamber";
      first = (964, 734);
      xs = (961, 967);
      ys = (734, 737);
      tall = 20;
    };
    (* Kyogre, testing-23 *)
    {
      room = "Kyogre pedestal";
      first = (963, 742);
      xs = (960, 966);
      ys = (742, 746);
      tall = 20;
    };
    {
      room = "Kyogre chamber";
      first = (965, 746);
      xs = (960, 966);
      ys = (743, 746);
      tall = 20;
    };
    (* The Soul room (Latios, Latias), 2026-11-29-01-static-rng-testing-1 .. 9:
       two standing tiles at the pedestal. *)
    {
      room = "Soul pedestal";
      first = (964, 732);
      xs = (962, 967);
      ys = (732, 736);
      tall = 20;
    };
    {
      room = "Soul pedestal";
      first = (962, 740);
      xs = (962, 968);
      ys = (738, 742);
      tall = 20;
    };
    {
      room = "Soul pedestal";
      first = (965, 749);
      xs = (964, 969);
      ys = (748, 752);
      tall = 20;
    };
    (* The Soul room's pedestal, a save one tile further south: run frames of
       2026-11-29-01-static-rng-testing-11 (640x360, scaled up). *)
    {
      room = "Soul pedestal, one tile south";
      first = (966, 827);
      xs = (966, 969);
      ys = (825, 827);
      tall = 20;
    };
    {
      room = "Soul chamber";
      first = (969, 589);
      xs = (966, 970);
      ys = (586, 589);
      tall = 30;
    };
    {
      room = "Soul chamber";
      first = (970, 587);
      xs = (966, 970);
      ys = (586, 589);
      tall = 30;
    };
  ]

let frame_w = 1920.
let frame_h = 1080.
let eye_w = 18

(* The capture box's pixels, as the daemon sizes them at 1080p. *)
let capture_pixels =
  let b = ETC.capture_box in
  ( int_of_float (Float.round (b.x *. frame_w)),
    int_of_float (Float.round (b.y *. frame_h)),
    int_of_float (Float.round (b.w *. frame_w)),
    int_of_float (Float.round (b.h *. frame_h)) )

let site_w = Bdsp_readers.Eye_blink_sites.width
let site_h = Bdsp_readers.Eye_blink_sites.height

(* The site the cut works in (Eye_blink_sites, 89x87), centred on the eye at
   every logged placement, lies wholly in the capture box: the cut sees the
   same surroundings in every room as it did in the hand-measured boxes. *)
let test_capture_box_holds_every_room _ =
  let cx0, cy0, cw, ch = capture_pixels in
  let site_fits l (x, y) =
    let ex = x + (eye_w / 2) and ey = y + (l.tall / 2) in
    ex - (site_w / 2) >= cx0
    && ey - (site_h / 2) >= cy0
    && ex + (site_w / 2) <= cx0 + cw
    && ey + (site_h / 2) <= cy0 + ch
  in
  List.iter
    (fun l ->
      let x0, x1 = l.xs and y0, y1 = l.ys in
      assert_that
        ( l.room,
          List.for_all (site_fits l) [ (x0, y0); (x1, y1); (x0, y1); (x1, y0) ]
        )
        (field snd (equal_to true)))
    logged

(* The track box made from each run's first placement holds every later one,
   template and all. *)
let test_track_box_holds_the_run _ =
  let cx0, cy0, cw, ch = capture_pixels in
  List.iter
    (fun l ->
      let fx, fy = l.first in
      let b =
        Switch.Picture_box.around_pixels ~capture:ETC.capture_box ~width:cw
          ~height:ch ~margin:12 ~x:(fx - cx0) ~y:(fy - cy0) ~w:eye_w ~h:l.tall
      in
      let x0, x1 = l.xs and y0, y1 = l.ys in
      let inside px py =
        let x = float_of_int px /. frame_w and y = float_of_int py /. frame_h in
        x >= b.x -. 1e-9
        && y >= b.y -. 1e-9
        && x <= b.x +. b.w +. 1e-9
        && y <= b.y +. b.h +. 1e-9
      in
      assert_that
        (l.room, inside x0 y0 && inside (x1 + eye_w) (y1 + l.tall))
        (field snd (equal_to true)))
    logged

(* Run frames of the Soul room's pedestal (eye_box/, console A, 2026-11-29):
   gray crops of the 640x360 frames saved beside the wire log, x 288-351, y
   180-309 (the capture box), by dev/reader_fixtures/eye_surroundings.py; and
   the hand-cut template player_eye_soul_room.png (18x20 at 1080p), gray. The
   crops are scaled up three times (bilinear, as OpenCV's INTER_LINEAR) to the
   1080p pixels the daemon's NCC sees. *)
let read_pgm name : Bdsp_readers.Gray_image.t =
  let text =
    In_channel.with_open_bin
      (Filename.concat "eye_box" (name ^ ".pgm"))
      In_channel.input_all
  in
  Scanf.sscanf text "P5\n%d %d\n255\n%n" (fun width height start ->
      {
        Bdsp_readers.Gray_image.width;
        height;
        pixels = String.sub text start (width * height);
      })

let scale = 3

(* Where an output pixel's centre falls on the source axis: its lower
   neighbour and the weight of the upper one. *)
let source_at o n =
  let s = ((float_of_int o +. 0.5) /. float_of_int scale) -. 0.5 in
  let s = Float.min (Float.max s 0.) (float_of_int (n - 1)) in
  let i = int_of_float s in
  (i, min (i + 1) (n - 1), s -. float_of_int i)

let scaled_up (g : Bdsp_readers.Gray_image.t) : Bdsp_readers.Gray_image.t =
  let width = g.width * scale and height = g.height * scale in
  let v x y = float_of_int (Bdsp_readers.Gray_image.get g x y) in
  let pixel p =
    let x0, x1, fx = source_at (p mod width) g.width
    and y0, y1, fy = source_at (p / width) g.height in
    let row y = (v x0 y *. (1. -. fx)) +. (v x1 y *. fx) in
    let value = (row y0 *. (1. -. fy)) +. (row y1 *. fy) in
    Char.chr (max 0 (min 255 (int_of_float (Float.round value))))
  in
  {
    Bdsp_readers.Gray_image.width;
    height;
    pixels = String.init (width * height) pixel;
  }

(* The crops' corner, and the capture box's pixels, at 1080p. *)
let crop_x = 864
let crop_y = 540

let in_capture_box frame =
  let x0, y0, w, h = capture_pixels in
  Option.get
    (Bdsp_readers.Gray_image.crop
       (scaled_up (read_pgm frame))
       ~x:(x0 - crop_x) ~y:(y0 - crop_y) ~w ~h)

(* The template's best placement over the whole capture box: its score and
   corner at 1080p. *)
let located frame =
  let image = in_capture_box frame in
  let p =
    Option.get
      (Bdsp_readers.Gray_image.best_ncc image
         ~template:(read_pgm "player_eye_soul_room")
         ~x:0 ~y:0
         ~reach:(max image.width image.height))
  in
  let x0, y0, _, _ = capture_pixels in
  (p.score, (x0 + p.x, y0 + p.y))

(* At the usual spot the eye sits at y 751-752; one tile south at 825-827,
   below the old box's bottom edge (0.76, y 821). Either is found, at its
   place, above the score a given template must reach; nothing else in the
   box comes near. *)
let test_located_on_run_frames _ =
  List.iter
    (fun (frame, (ys0, ys1)) ->
      let score, (x, y) = located frame in
      assert_that (frame, score, x, y)
        (all_of
           [
             field
               (fun (_, s, _, _) -> s)
               (ge (module Float_ord) (ETC.min_given_score +. 0.1));
             field
               (fun (_, _, x, _) -> x)
               (is_between (module Int_ord) ~low:962 ~high:970);
             field
               (fun (_, _, _, y) -> y)
               (is_between (module Int_ord) ~low:ys0 ~high:ys1);
           ]))
    [
      ("usual_t60", (750, 753));
      ("usual_t400", (750, 753));
      ("south_t60", (824, 828));
      ("south_t400", (824, 828));
    ]

let () =
  run_test_tt_main
    ("eye_template_capture"
    >::: [
           "cut then search" >:: test_cut_then_search;
           "watches the capture box" >:: test_watches_the_capture_box;
           "no blinks stops" >:: test_no_blinks_stops;
           "given template: located, then tracked" >:: test_given;
           "given template not found" >:: test_given_not_found;
           "given template found late" >:: test_given_found_late;
           "given template on run frames" >:: test_located_on_run_frames;
           "capture box holds every room" >:: test_capture_box_holds_every_room;
           "track box holds the run" >:: test_track_box_holds_the_run;
         ])
