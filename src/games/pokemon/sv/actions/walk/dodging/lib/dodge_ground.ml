module Centering = Sv_avoid.Ground_centering

type look = {
  reading : Centering.reading;
  deg : float;  (** the turn that centres the walk; [0.] for none *)
}

type t = { centring : Centering.state; last : look option }

let start = { centring = Centering.initial; last = None }

let seen t reading =
  let centring, deg = Centering.step t.centring reading in
  { centring; last = Some { reading; deg } }

(* On its line a walk runs over ground its recording proved, open or beside a
   rock. This far off it the recording proves nothing. *)
let off_line = 0.3

let is_off_line (known : Known_on_plane.t) =
  Float.abs (Sv_avoid.Line_place.off_line known.walk) >= off_line

let centres t known = Centering.engaged t.centring && is_off_line known

let dodges (known : Known_on_plane.t) ~t_ms =
  Sv_avoid.Planned_dodge.escaping known.plan ~t_ms
  || Sv_avoid.Planned_dodge.dodging known.plan

let turn t known ~began_ms ~t_ms ~want =
  match t.last with
  | Some { reading; deg } when not (dodges known ~t_ms) ->
      let centred =
        deg <> 0. && is_off_line known
        && Centering.only_a_side_is_clear reading
        && t_ms >= began_ms
      in
      if centred then deg else Centering.clamp_away_from_hazard reading want
  | Some _ | None -> want
