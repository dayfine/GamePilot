(* The no-signal reader on console A's capture of its card's colour bars with no
   HDMI signal (images/no-signal-bars.png, 2026-11-29, issue #417) and on every
   other frame kept: console B's HOME, user select, black, Game Freak intro and
   FireRed load menu on the GBA picture (fixtures/switch.probes.jsonl), and the
   same with System Settings, the keyboards and PLZA's and BDSP's full-screen
   frames on the whole frame (fixtures/no_signal.probes.jsonl). Then on each
   frame with its colours shifted as another capture card might show them
   (switch.shifted.probes.jsonl, the bars alone in
   no_signal.shifted.probes.jsonl; regen_fixture.sh: brightness times 0.9 and
   1.1, one channel plus or minus 12, 10% toward mid-grey). Only the bars read
   as no signal. The margins cases report the headroom against No_signal's
   thresholds (on 160 at least, off 96 at most, stddev sum 10 at most). *)

open Switch

let gba = Wire.read_image_probes "switch.probes.jsonl"
let gba_shifted = Wire.read_image_probes "switch.shifted.probes.jsonl"
let native = Wire.read_image_probes "no_signal.probes.jsonl"
let native_shifted = Wire.read_image_probes "no_signal.shifted.probes.jsonl"
let frame probes : Wire.frame = { seq = 1; t_ms = 0.; probes }
let is_bars image = Filename.basename image = "no-signal-bars.png"
let read b = if b then "no signal" else "a picture"

let shown_cases viewport fixtures =
  List.map
    (fun (image, probes) : Table_test.case ->
      {
        name = viewport ^ ": " ^ image;
        input = (fun () -> read (No_signal.shown (frame probes)));
        expectation = read (is_bars image);
      })
    fixtures

(* The weakest margins over the bars among [fixtures]. *)
let bars_margins fixtures () =
  let margins =
    List.filter_map
      (fun (image, probes) ->
        if is_bars image then No_signal.margins (frame probes) else None)
      fixtures
  in
  match margins with
  | [] -> "no bars"
  | first :: rest ->
      let g =
        List.fold_left
          (fun (a : No_signal.margins) (b : No_signal.margins) :
               No_signal.margins ->
            {
              weakest_on = Float.min a.weakest_on b.weakest_on;
              strongest_off = Float.max a.strongest_off b.strongest_off;
              noisiest = Float.max a.noisiest b.noisiest;
            })
          first rest
      in
      Printf.sprintf "%d frames: on %.0f, off %.0f, stddev %.0f"
        (List.length margins) g.weakest_on g.strongest_off g.noisiest

let margins_case name fixtures expectation : Table_test.case =
  { name; input = bars_margins fixtures; expectation }

let () =
  Table_test.run "no_signal"
    ([
       margins_case "the bars on the whole frame: margins" native
         "1 frames: on 253, off 10, stddev 0";
       margins_case "the bars on the GBA picture: margins" gba
         "1 frames: on 253, off 10, stddev 0";
       margins_case "the bars shifted, on the whole frame: the weakest margins"
         native_shifted "9 frames: on 228, off 22, stddev 0";
       margins_case "the bars shifted, on the GBA picture: the weakest margins"
         gba_shifted "9 frames: on 228, off 22, stddev 0";
     ]
    @ shown_cases "whole frame" native
    @ shown_cases "whole frame, shifted" native_shifted
    @ shown_cases "GBA picture" gba
    @ shown_cases "GBA picture, shifted" gba_shifted)
