module EBR = Bdsp_readers.Eye_blink_reader
module EBF = Bdsp_readers.Eye_blink_frames
module ECM = Bdsp_readers.Eye_change_maps
module Cut = Bdsp_readers.Eye_template_cut
module GI = Bdsp_readers.Gray_image

type settings = {
  grow_x : float;  (** added to the search box on each side, of the frame *)
  grow_top : float;
  grow_bottom : float;
  chunk_ms : float;  (** frames watched between two looks for blinks *)
  max_capture_ms : float;
  await_ms : int;
  margin : int;  (** game pixels of sway around the template *)
  min_rolls : int;
}

let settings =
  {
    grow_x = 0.008;
    grow_top = 0.017;
    grow_bottom = 0.019;
    chunk_ms = 10_000.;
    max_capture_ms = 60_000.;
    await_ms = 1000;
    margin = 12;
    min_rolls = 2;
  }

let capture_box (b : Wire.box) : Wire.box =
  let x = Float.max 0. (b.x -. settings.grow_x) in
  let y = Float.max 0. (b.y -. settings.grow_top) in
  {
    x;
    y;
    w = Float.min (1. -. x) (b.w +. (2. *. settings.grow_x));
    h = Float.min (1. -. y) (b.h +. settings.grow_top +. settings.grow_bottom);
  }

let search_box ~(capture : Wire.box) ~width ~height (c : Cut.cut) : Wire.box =
  let px = capture.w /. float_of_int width
  and py = capture.h /. float_of_int height in
  let m = settings.margin in
  let x = Float.max 0. (capture.x +. (float_of_int (c.x - m) *. px)) in
  let y = Float.max 0. (capture.y +. (float_of_int (c.y - m) *. py)) in
  {
    x;
    y;
    w = Float.min (1. -. x) (float_of_int (c.template.width + (2 * m)) *. px);
    h = Float.min (1. -. y) (float_of_int (c.template.height + (2 * m)) *. py);
  }

type capture = { frames : ECM.t; mutable last_seq : int }

let record id capture (m : Effects.measurements) =
  if m.seq <> capture.last_seq then
    match Option.bind (Effects.probe m id) GI.of_probe with
    | Some image ->
        capture.last_seq <- m.seq;
        ECM.add capture.frames { ECM.t_ms = m.t_ms; image }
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
    List.length (EBF.find capture.frames).rolls >= settings.min_rolls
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

let describe ~place ~(capture : Wire.box) ~width ~height (c : Cut.cut) =
  let frame_x =
    int_of_float (Float.round (capture.x *. float_of_int width /. capture.w))
  and frame_y =
    int_of_float (Float.round (capture.y *. float_of_int height /. capture.h))
  in
  Printf.sprintf
    "bdsp.static_rng: %s eye template %dx%d at (%d, %d): open %.3f, shallowest \
     blink %.3f, blinks at %s"
    (place_name place) c.template.width c.template.height (frame_x + c.x)
    (frame_y + c.y) c.open_score c.closed_score
    (String.concat ", " (List.map (Printf.sprintf "%.2fs") c.rolls))

let upload ~id ~place ~capture ~width ~height (c : Cut.cut) =
  Result.map
    (fun png ->
      Effects.show_log (describe ~place ~capture ~width ~height c);
      Effects.save_run_frame
        (Printf.sprintf "eye_template_%s.png" (place_name place));
      {
        EBR.id;
        box = search_box ~capture ~width ~height c;
        template = Effects.upload_template png;
      })
    (Png_encoding.encode_gray ~width:c.template.width ~height:c.template.height
       c.template.pixels)

let refusal ~place frames e =
  Printf.sprintf
    "bdsp.static_rng: could not cut the %s eye template from %d frames: %s \
     (set GAMEPILOT_BDSP_%s_EYE_PNG to a hand-cut crop to skip the cut)"
    (place_name place) (ECM.length frames) e
    (match place with Pedestal -> "PLAYER" | Chamber -> "CHAMBER")

let watch_eye ~place ~probe_id probe =
  Effects.show_log
    (Printf.sprintf "bdsp.static_rng: watching the %s eye for blinks..."
       (place_name place));
  Effects.with_probes [ probe ] (fun () ->
      capture_frames probe_id
        { frames = ECM.create (); last_seq = -1 }
        ~start:(Effects.now ()))

let cut_from ~id ~place ~capture frames =
  match Cut.cut frames with
  | Error e -> Error (refusal ~place frames e)
  | Ok c ->
      let image = (ECM.frame frames 0).image in
      upload ~id ~place ~capture ~width:image.width ~height:image.height c

let cut_now ~picture ~id ~place box =
  let capture = capture_box box in
  let probe_id = id ^ ".capture" in
  match capture_probe ~picture ~id:probe_id capture with
  | None ->
      Error
        (Printf.sprintf "the %s eye box is outside the picture"
           (place_name place))
  | Some probe ->
      cut_from ~id ~place ~capture (watch_eye ~place ~probe_id probe)

type state =
  | Ready of EBR.target
  | Pending of {
      picture : Wire.box;
      id : string;
      place : place;
      box : Wire.box;
    }

type t = { mutable state : state }

let given target = { state = Ready target }

let cut_on_first_use ~picture ~id ~place box =
  { state = Pending { picture; id; place; box } }

let target t =
  match t.state with
  | Ready target -> Ok target
  | Pending { picture; id; place; box } ->
      Result.map
        (fun target ->
          t.state <- Ready target;
          target)
        (cut_now ~picture ~id ~place box)
