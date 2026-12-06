let probe_id = "swsh.hay_bales"

(* The top strip shows the next pen's bales beyond this pen's; the bottom of
   the frame is the pen's dirt near the player, which bright sun turns orange. *)
let top_strip = 54
let bottom_y = 760

let search_box : Switch.Native_box.t =
  {
    x = 0;
    y = top_strip;
    w = Switch.Native_box.frame_width;
    h = bottom_y - top_strip;
  }

(* The bales read 185/122/24 at their median; sunlit dirt has green 135 and
   more. *)
let orange = [ Switch.Find_probe.filter { min = 0xff965000; max = 0xffff8741 } ]

(* A far stack of bales below the top strip is about 10000 pixels; the board's
   orange digits are a few hundred each. *)
let min_area = 8000.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id search_box
    (Wire.Blob_find.params ~filters:orange ~min_area ())

let read m = Switch.Find_probe.read m probe_id
let in_view m = read m <> []
