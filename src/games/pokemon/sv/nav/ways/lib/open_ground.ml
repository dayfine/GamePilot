module Ways = Sv_ground_shape.Ways_ahead

let wrap = Sv_rules.Goal_route.wrap

(* Every 5 degrees, as the ways are read, to square on both sides. *)
let step_deg = 5
let steps_aside = 18

(* A way counts with its neighbours up to 10 degrees off: about the player's
   own width at 2 s of running. *)
let neighbours = 2

(* How far from the aim, in degrees, open ground still draws. Further aside it is
   another way, not the lane's width. *)
let draws_deg = 30.

(* Of the 37 directions about the aim. With fewer seen, the middle of the open
   ground is only the middle of what the camera shows. *)
let least_directions = 8

(* How far the ground went on, on average, each way from [ahead], and how often
   it was safe to run on. *)
let ground shown ~ahead =
  let far = Array.make ((2 * steps_aside) + 1) (0., 0, 0) in
  let add camera (way : Ways.way) =
    let aside = wrap (camera +. way.turn -. ahead) /. Float.of_int step_deg in
    let i = Float.to_int (Float.round aside) + steps_aside in
    if way.found <> Unseen && i >= 0 && i < Array.length far then
      let sum, safe, n = far.(i) in
      let is_safe = if way.found = Clear then 1 else 0 in
      far.(i) <- (sum +. way.at, safe + is_safe, n + 1)
  in
  let of_picture (s : Way_shown.t) =
    let of_near (near : Way_shown.near) =
      List.iter (add near.camera) near.ways
    in
    Option.iter of_near s.near
  in
  List.iter of_picture shown;
  let mean (sum, safe, n) =
    let of_all v = v /. Float.of_int n in
    if n = 0 then None else Some (of_all sum, of_all (Float.of_int safe))
  in
  Array.map mean far

let with_neighbours far i =
  let near = List.init ((2 * neighbours) + 1) (fun k -> i + k - neighbours) in
  let at k = if k < 0 || k >= Array.length far then None else far.(k) in
  match List.filter_map at near with
  | [] -> (0., 0.)
  | found ->
      let add (d, s) (d', s') = (d +. d', s +. s') in
      let far, safe = List.fold_left add (0., 0.) found in
      let n = Float.of_int (List.length found) in
      (far /. n, safe /. n)

let middle far ~aim =
  let weigh (sum, all) i =
    let aside = Float.of_int ((i - steps_aside) * step_deg) in
    let off = (aside -. aim) /. draws_deg in
    let far, safe = with_neighbours far i in
    let weight = far *. far *. safe *. Float.exp (-.off *. off /. 2.) in
    (sum +. (weight *. aside), all +. weight)
  in
  let every = List.init (Array.length far) Fun.id in
  let sum, all = List.fold_left weigh (0., 0.) every in
  if all > 0. then sum /. all else aim

let toward shown ~aim ~ahead =
  let far = ground shown ~ahead in
  let seen = Array.to_list far |> List.filter_map Fun.id in
  if List.length seen < least_directions then None else Some (middle far ~aim)
