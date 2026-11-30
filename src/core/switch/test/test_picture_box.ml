(* Picture_box.around_pixels: where to look next for something found in a
   capture's pixels, a margin around it, as a box of the frame. *)

let case name input expectation = { Table_test.name; input; expectation }

let show (b : Wire.box) =
  Printf.sprintf "(%.4f, %.4f, %.4f, %.4f)" b.x b.y b.w b.h

(* A 192x281 pixel capture of the box at (0.45, 0.50), 0.10 x 0.26 of a
   1920x1080 frame: one pixel is 1/1920 by 1/1080 of it. *)
let capture : Wire.box = { x = 0.45; y = 0.50; w = 0.10; h = 0.26 }

let around ?(capture = capture) ~x ~y () : string =
  show
    (Switch.Picture_box.around_pixels ~capture ~width:192 ~height:281 ~margin:12
       ~x ~y ~w:18 ~h:20)

let () =
  Table_test.run "picture_box"
    [
      case
        "an 18x20 eye at (100, 200): 12 pixels around it, from (952, 728) of \
         the frame"
        (around ~x:100 ~y:200) "(0.4958, 0.6740, 0.0219, 0.0407)";
      case "at the capture's corner the box starts 12 pixels before it"
        (around ~x:0 ~y:0) "(0.4438, 0.4889, 0.0219, 0.0407)";
      case "at the frame's corner it is kept inside"
        (around ~capture:{ capture with x = 0.; y = 0. } ~x:0 ~y:0)
        "(0.0000, 0.0000, 0.0219, 0.0407)";
    ]
