type t = { mutable held_at : float option; mutable read_at : float option }

let create () = { held_at = None; read_at = None }

let holding t =
  if Option.is_none t.held_at then t.held_at <- Some (Effects.now ())

let watch t (interrupt : Grid_walker.Leg_interrupt.t) =
  match interrupt.kind with
  | Dialogue ->
      let seen (m : Effects.measurements) =
        let up = interrupt.seen m in
        if up then t.read_at <- Some m.t_ms;
        up
      in
      { interrupt with seen }
  | _ -> interrupt

(* A trainer beside the player speaks soonest. *)
let soonest_ms = Trainer_sight.text_shows_ms ~distance:1

let before_any_step t =
  match (t.held_at, t.read_at) with
  | Some held, Some read -> read -. held < Float.of_int soonest_ms
  | _ -> false
