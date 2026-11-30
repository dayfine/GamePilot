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
  locate_ms : float;  (** frames a given template is searched for in *)
  max_locate_ms : float;  (** searched at most, while it stays under: *)
  min_given_score : float;  (** its best score there must reach this *)
  ms_per_s : float;
}

let settings =
  {
    chunk_ms = 10_000.;
    max_capture_ms = 60_000.;
    await_ms = 1000;
    margin = 12;
    min_rolls = 2;
    locate_ms = 1000.;
    max_locate_ms = 15_000.;
    min_given_score = 0.8;
    ms_per_s = 1000.;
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
let min_given_score = settings.min_given_score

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
    "bdsp.static_rng: could not cut the %s eye template from %d frames: %s%s \
     (set GAMEPILOT_BDSP_%s_EYE_PNG to a hand-cut crop to skip the cut)"
    (place_name place) (ECM.length frames) e (hint place)
    (match place with Pedestal -> "PLAYER" | Chamber -> "CHAMBER")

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

(* A given template's best placement in the capture box over [locate_ms] of
   frames, and the capture's size in pixels (its gray probe says). *)
type located = {
  score : float;
  fx : float;  (** the placement's corner, of the picture *)
  fy : float;
  size : (int * int) option;
}

let locate_step ~gray_id ~ncc_id best (m : Effects.measurements) =
  let size =
    match Option.bind (Effects.probe m gray_id) GI.of_probe with
    | Some image -> Some (image.width, image.height)
    | None -> best.size
  in
  match Effects.probe m ncc_id with
  | Some (Wire.Template_ncc { score; x; y }) when score > best.score ->
      { score; fx = x; fy = y; size }
  | _ -> { best with size }

(* The best placement over [locate_ms] of frames, or up to [max_locate_ms]
   while it stays under [min_given_score]: a blink or an opening dialog does
   not refuse the eye; a player out of the box fails in seconds. *)
let watch_given ~gray_id ~ncc_id probes =
  let best = ref { score = -1.; fx = 0.; fy = 0.; size = None } in
  let start = Effects.now () in
  let enough = start +. settings.locate_ms
  and give_up = start +. settings.max_locate_ms in
  let seen (m : Effects.measurements) =
    best := locate_step ~gray_id ~ncc_id !best m;
    (m.t_ms >= enough && !best.score >= settings.min_given_score)
    || m.t_ms >= give_up
  in
  let timeout_ms = int_of_float settings.max_locate_ms + settings.await_ms in
  let watch () = Effects.await ~timeout_ms seen in
  ignore (Effects.with_probes probes watch : Effects.awaited);
  Effects.renew_lease ();
  !best

let png_size png =
  let ihdr_width = 16 and ihdr_height = 20 and header = 24 in
  if String.length png < header || String.sub png 1 3 <> "PNG" then None
  else
    Some
      ( Int32.to_int (String.get_int32_be png ihdr_width),
        Int32.to_int (String.get_int32_be png ihdr_height) )

(* The placement's corner in the capture's pixels. *)
let capture_pixel f ~origin ~span ~pixels =
  int_of_float (Float.round ((f -. origin) /. span *. float_of_int pixels))

let track_given ~id ~place ~template ~tw ~th (l : located) (width, height) =
  let x =
    capture_pixel l.fx ~origin:capture_box.x ~span:capture_box.w ~pixels:width
  and y =
    capture_pixel l.fy ~origin:capture_box.y ~span:capture_box.h ~pixels:height
  in
  let frame_x, frame_y = frame_corner ~width ~height in
  Effects.show_log
    (Printf.sprintf
       "bdsp.static_rng: given %s eye template %dx%d found at (%d, %d): %.3f"
       (place_name place) tw th (frame_x + x) (frame_y + y) l.score);
  {
    EBR.id;
    box =
      Switch.Picture_box.around_pixels ~capture:capture_box ~width ~height
        ~margin:settings.margin ~x ~y ~w:tw ~h:th;
    template;
  }

let given_refusal place score =
  Printf.sprintf
    "bdsp.static_rng: %s eye not found in the capture box in %.0fs: the given \
     template scores at most %.3f there, under %.2f%s"
    (place_name place)
    (settings.max_locate_ms /. settings.ms_per_s)
    score settings.min_given_score (hint place)

(* The template's best placement in the box over [locate_ms] of frames, or up
   to [max_locate_ms] while it stays under [min_given_score] (see
   [watch_given]). *)
let search_given ~id ~box template =
  let gray_id = id ^ ".capture" and ncc_id = id ^ ".locate" in
  watch_given ~gray_id ~ncc_id
    [
      Wire.gray_pixels_probe ~id:gray_id ~box ~delivery:Every;
      Wire.template_ncc_probe ~id:ncc_id ~box ~delivery:Every ~template;
    ]

let track_found ~id ~place ~template ~tw ~th (l : located) =
  match l.size with
  | None ->
      Error
        (Printf.sprintf "bdsp.static_rng: no frame of the %s eye box came"
           (place_name place))
  | Some _ when l.score < settings.min_given_score ->
      Error (given_refusal place l.score)
  | Some size -> Ok (track_given ~id ~place ~template ~tw ~th l size)

let locate_given ~picture ~id ~place png =
  match (png_size png, Switch.Picture_box.clipped ~picture capture_box) with
  | None, _ -> Error "bdsp.static_rng: the given eye template is not a PNG"
  | _, None -> Error (outside place)
  | Some (tw, th), Some box ->
      let template = Effects.upload_template png in
      search_given ~id ~box template |> track_found ~id ~place ~template ~tw ~th

type how = Cut | Given of string

type state =
  | Ready of EBR.target
  | Pending of { picture : Wire.box; id : string; place : place; how : how }

type t = { mutable state : state }

let cut_on_first_use ~picture ~id ~place =
  { state = Pending { picture; id; place; how = Cut } }

let given_on_first_use ~picture ~id ~place png =
  { state = Pending { picture; id; place; how = Given png } }

let make ~picture ~id ~place = function
  | Cut -> cut_now ~picture ~id ~place
  | Given png -> locate_given ~picture ~id ~place png

let keep t target =
  t.state <- Ready target;
  target

let target t =
  match t.state with
  | Ready target -> Ok target
  | Pending { picture; id; place; how } ->
      Result.map (keep t) (make ~picture ~id ~place how)
