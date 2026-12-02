(* Measured on Shield console B (2026-12-02, wild Skwovet):
   y = 620 + i*115, x = 1620, w = 120, h = 10 -> selected pill is (7,7,7) sd 0,
   unselected pills are (253,253,253) sd <= 3. *)
let slots = 4
let first_y = 620
let step_y = 115
let slot_id i = Printf.sprintf "swsh.battle_pill%d" i

let slot_box i : Switch.Native_box.t =
  { x = 1620; y = first_y + (i * step_y); w = 120; h = 10 }

let probes ~picture =
  List.concat_map
    (fun i -> Switch.Box_color.probe ~picture ~id:(slot_id i) (slot_box i))
    (List.init slots Fun.id)

let max_black = 35.
let min_white = 220.
let max_spread = 20.

let is_solid (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= max_spread

let is_black (s : Switch.Solid_color.stats) =
  is_solid s && s.mean.r <= max_black && s.mean.g <= max_black
  && s.mean.b <= max_black

let is_white (s : Switch.Solid_color.stats) =
  is_solid s && s.mean.r >= min_white && s.mean.g >= min_white
  && s.mean.b >= min_white

let selected_slot m =
  let readings =
    List.init slots (fun i -> (i, Switch.Solid_color.stats m (slot_id i)))
  in
  let blacks =
    List.filter_map
      (fun (i, s) ->
        match s with Some s when is_black s -> Some i | _ -> None)
      readings
  in
  let whites =
    List.filter
      (fun (_, s) -> match s with Some s -> is_white s | None -> false)
      readings
  in
  match (blacks, List.length whites) with
  | [ i ], n when n = slots - 1 -> Some i
  | _ -> None

let shown m = Option.is_some (selected_slot m)
