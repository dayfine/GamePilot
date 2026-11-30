(* A stand-in for the battle's X-button ball carousel as console A showed it
   (2026-11-30): one ball of the Bag at a time, in the Bag's order, wrapping at
   both ends, and opening on the ball last thrown. The probes are
   Bdsp_readers.Ball_carousel's: the name and count boxes' strips, and each
   ball's icon score on the shown one. *)

type t = { balls : string array; mutable index : int }

(* Console A's balls, 2026-11-30. *)
let console_a =
  [
    "Poké Ball";
    "Premier Ball";
    "Great Ball";
    "Dusk Ball";
    "Quick Ball";
    "Dive Ball";
    "Nest Ball";
    "Net Ball";
    "Ultra Ball";
    "Luxury Ball";
  ]

let make ?(index = 0) balls = { balls = Array.of_list balls; index }

(* Stand-in PNG bytes for Battle_catch.run: the fake's upload takes any. *)
let icon_pngs =
  List.map
    (fun (name, _) -> (name, "png"))
    Bdsp_readers.Ball_carousel.icon_assets

let move t delta =
  let n = Array.length t.balls in
  t.index <- (((t.index + delta) mod n) + n) mod n

let shown t = t.balls.(t.index)
let own_score = 0.0005
let other_score = 0.04

(* The probe id of a ball's icon, as the reader subscribes it. *)
let icon_id name =
  match
    Bdsp_readers.Ball_carousel.probes
      ~picture:{ x = 0.; y = 0.; w = 1.; h = 1. }
      ~icons:[ (name, "icon") ]
  with
  | [ _; _; icon ] -> icon.id
  | _ -> failwith ("no icon probe for " ^ name)

let strip id = (id, Wire.Color_count { fraction = 1.0; mean = None })

let probes t =
  strip "bdsp_ball_name_box"
  :: strip "bdsp_ball_count_box"
  :: List.map
       (fun (name, _) ->
         let score = if shown t = name then own_score else other_score in
         (icon_id name, Wire.Template_match { score; x = 0.; y = 0. }))
       icon_pngs
