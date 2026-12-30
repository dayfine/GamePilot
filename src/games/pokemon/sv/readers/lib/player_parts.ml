open Standout_shapes

type part = {
  place : box;  (** where its middle is, in every stride and turn *)
  least_width : float;
}

(* As the player turns, the head goes this far to either side. *)
let hair =
  {
    place = { left = 780.; right = 1240.; top = 500.; bottom = 640. };
    least_width = 50.;
  }

let half = 0.5
let as_low_as_a_head b = (b.top +. b.bottom) *. half >= hair.place.top

let at part b =
  let x = (b.left +. b.right) *. half and y = (b.top +. b.bottom) *. half in
  let p = part.place in
  x >= p.left && x <= p.right && y >= p.top && y <= p.bottom
  && width b >= part.least_width

let share_on box blobs =
  let on = List.filter (fun b -> touch box (box_around b [])) blobs in
  pixels_of_all on /. (width box *. height box)

(* The brown of the hair has no yellow or orange in it. *)
let most_bright = 0.02
let is_hair ~brights box = at hair box && share_on box brights <= most_bright

(* The pack's red and pink, over the box of its light violet: 0.31 and more. By
   an Espeon or a Venomoth it is 0.04 at most; a Masquerain or a Braviary has as
   much as the pack, but was seen higher up than a head. *)
let least_red = 0.25
let is_pack ~reds box = as_low_as_a_head box && share_on box reds >= least_red
