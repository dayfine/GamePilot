module EBR = Bdsp_readers.Eye_blink_reader
module ECM = Bdsp_readers.Eye_change_maps
module Cut = Bdsp_readers.Eye_template_cut
module GI = Bdsp_readers.Gray_image

type settings = {
  chunk_ms : float;  (** frames watched between two looks for blinks *)
  max_capture_ms : float;
  await_ms : int;
  margin : int;  (** game pixels of sway around the template *)
  min_rolls : int;
}

let settings =
  {
    chunk_ms = 10_000.;
    max_capture_ms = 60_000.;
    await_ms = 1000;
    margin = 12;
    min_rolls = 2;
  }

(* Console A's eye, template top-left corners at 1080p (wire logs of
   2026-11-27 and 11-29): Groudon's and Kyogre's pedestal and chamber at
   x 960-967, y 734-746; the Soul room's pedestal at x 962-969, y 732-752 (two
   standing tiles) and, a save one tile further south (run frames of
   2026-11-29, testing-11), at x 966-969, y 825-827; its chamber at x 966-970,
   y 586-589. Templates are 18 wide and up to 30 tall. The box takes in both
   eyes and an 89x87 site around either (Eye_blink_sites) wherever they sit in
   that range, with room for other rooms and looks: x 864-1056, y 540-929.
   Above it hovers the Soul chamber's Latios or Latias; its bottom rows hold
   the top of the dialog box, still while the player is frozen. *)
let capture_box : Wire.box = { x = 0.45; y = 0.50; w = 0.10; h = 0.36 }

let search_box ~width ~height ~x ~y ~(template : GI.t) =
  Switch.Picture_box.around_pixels ~capture:capture_box ~width ~height
    ~margin:settings.margin ~x ~y ~w:template.width ~h:template.height

type capture = { frames : ECM.t; mutable last_seq : int }

let record id capture (m : Effects.measurements) =
  if m.seq <> capture.last_seq then
    match Option.bind (Effects.probe m id) GI.of_probe with
    | Some image ->
        capture.last_seq <- m.seq;
        ECM.add capture.frames { ECM.t_ms = m.t_ms; image };
        ECM.settle capture.frames
    | None -> ()

(* Records frames until one reaches [deadline]; [false] when the frames stopped
   coming first. *)
let watch_until id capture deadline =
  let rec go since =
    match
      Effects.await ~timeout_ms:settings.await_ms (fun m ->
          record id capture m;
          m.t_ms >= deadline)
    with
    | Effects.Holds _ -> true
    | Effects.Timeout ->
        let now = Effects.now () in
        if now > since && now < deadline then go now else now >= deadline
  in
  go (Effects.now ())

(* Frames until two rolls or the longest capture, looking every chunk. *)
let rec capture_frames id capture ~start =
  let deadline =
    Float.min
      (Effects.now () +. settings.chunk_ms)
      (start +. settings.max_capture_ms)
  in
  let flowing = watch_until id capture deadline in
  Effects.renew_lease ();
  let enough =
    Bdsp_readers.Eye_blink_sites.rolls_seen capture.frames >= settings.min_rolls
  in
  if
    (not flowing) || enough
    || Effects.now () -. start >= settings.max_capture_ms
  then capture.frames
  else capture_frames id capture ~start

type place = Pedestal | Chamber

let place_name = function Pedestal -> "pedestal" | Chamber -> "chamber"

let capture_probe ~picture ~id box =
  Switch.Picture_box.clipped ~picture box
  |> Option.map (fun box -> Wire.gray_pixels_probe ~id ~box ~delivery:Every)

(* The capture's corner in the frame's pixels. *)
let frame_corner ~width ~height =
  ( int_of_float
      (Float.round (capture_box.x *. float_of_int width /. capture_box.w)),
    int_of_float
      (Float.round (capture_box.y *. float_of_int height /. capture_box.h)) )

let describe ~place ~width ~height (c : Cut.cut) =
  let frame_x, frame_y = frame_corner ~width ~height in
  Printf.sprintf
    "bdsp.static_rng: %s eye template %dx%d at (%d, %d): open %.3f, shallowest \
     blink %.3f, blinks at %s"
    (place_name place) c.template.width c.template.height (frame_x + c.x)
    (frame_y + c.y) c.open_score c.closed_score
    (String.concat ", " (List.map (Printf.sprintf "%.2fs") c.rolls))

let frame_name place = Printf.sprintf "eye_template_%s.png" (place_name place)

let upload ~id ~place ~width ~height (c : Cut.cut) =
  Result.map
    (fun png ->
      Effects.show_log (describe ~place ~width ~height c);
      Effects.save_run_frame (frame_name place);
      {
        EBR.id;
        box = search_box ~width ~height ~x:c.x ~y:c.y ~template:c.template;
        template = Effects.upload_template png;
      })
    (Png_encoding.encode_gray ~width:c.template.width ~height:c.template.height
       c.template.pixels)

(* What to check on the console when the eye is not in the box. *)
let hint = function
  | Pedestal -> " (is the player at the tablet facing south?)"
  | Chamber -> ""

let refusal ~place frames e =
  Printf.sprintf
    "bdsp.static_rng: could not cut the %s eye template from %d frames: %s%s"
    (place_name place) (ECM.length frames) e (hint place)

let watch_eye ~place ~probe_id probe =
  Effects.show_log
    (Printf.sprintf "bdsp.static_rng: watching the %s eye for blinks..."
       (place_name place));
  Effects.with_probes [ probe ] (fun () ->
      capture_frames probe_id
        { frames = ECM.create (); last_seq = -1 }
        ~start:(Effects.now ()))

let cut_from ~id ~place frames =
  match Bdsp_readers.Eye_blink_sites.cut frames with
  | Error e -> Error (refusal ~place frames e)
  | Ok c ->
      let image = (ECM.frame frames 0).image in
      upload ~id ~place ~width:image.width ~height:image.height c

let outside place =
  Printf.sprintf "the %s eye box is outside the picture" (place_name place)

let cut_now ~picture ~id ~place =
  let probe_id = id ^ ".capture" in
  match capture_probe ~picture ~id:probe_id capture_box with
  | None -> Error (outside place)
  | Some probe -> cut_from ~id ~place (watch_eye ~place ~probe_id probe)

type state =
  | Ready of EBR.target
  | Pending of { picture : Wire.box; id : string; place : place }

type t = { mutable state : state }

let cut_on_first_use ~picture ~id ~place =
  { state = Pending { picture; id; place } }

let keep t target =
  t.state <- Ready target;
  target

let target t =
  match t.state with
  | Ready target -> Ok target
  | Pending { picture; id; place } ->
      Result.map (keep t) (cut_now ~picture ~id ~place)
