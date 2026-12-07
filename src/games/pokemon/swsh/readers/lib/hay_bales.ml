let probe_id = "swsh.hay_bales"
let far_probe_id = "swsh.hay_bales.far"

(* The top strip shows the next pen's bales beyond this pen's, small, and this
   pen's from its south half; the bottom of the frame is the pen's dirt near
   the player, which bright sun turns orange. *)
let top_strip = 54
let bottom_y = 760

let search_box : Switch.Native_box.t =
  {
    x = 0;
    y = top_strip;
    w = Switch.Native_box.frame_width;
    h = bottom_y - top_strip;
  }

let strip_box : Switch.Native_box.t =
  { x = 0; y = 0; w = Switch.Native_box.frame_width; h = top_strip }

(* The bales read 185/122/24 at their median; sunlit dirt has green 135 and
   more. *)
let orange = [ Switch.Find_probe.filter { min = 0xff965000; max = 0xffff8741 } ]

(* A far stack of bales below the top strip is about 10000 pixels; the board's
   orange digits are a few hundred each. *)
let min_area = 8000.

(* This pen's bales in the strip are 4500 to 14000 pixels; the next pen's,
   seen past this pen's mat after its bales fell, a few hundred. *)
let far_min_area = 4000.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id search_box
    (Wire.Blob_find.params ~filters:orange ~min_area ())
  @ Switch.Find_probe.probe ~picture ~id:far_probe_id strip_box
      (Wire.Blob_find.params ~filters:orange ~min_area:far_min_area ())

let read m = Switch.Find_probe.read m probe_id
let in_view m = read m <> []
let far_in_view m = Switch.Find_probe.read m far_probe_id <> []

(* The cutscene's close-ups of the bales are 80000 pixels and more; in play,
   with the player in view below them, a far stack is up to 60000. *)
let close_up_area = 75000.
let area (b : Wire.Blob_find.blob) = b.w *. b.h *. b.fill

let falling m =
  List.exists (fun b -> area b >= close_up_area) (read m)
  && Wooloo_flock.player m = None
