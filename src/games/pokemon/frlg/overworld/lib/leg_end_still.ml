let dip_share = 0.93
let still_change = 3.0
let still_ms = 500

type t = {
  mutable recent : (float * float) list;  (** (at, brightness), oldest first *)
  mutable dipped : bool;
}

let create () = { recent = []; dipped = false }

(* Notes a frame's brightness: a dip below [dip_share] of the brightest frame
   of the last [Battle_flash.window_ms] marks the leg. *)
let note t ~at_ms ~now =
  let recent =
    List.filter (fun (at, _) -> at_ms -. at <= Battle_flash.window_ms) t.recent
  in
  let brightest = List.fold_left (fun b (_, x) -> Float.max b x) now recent in
  if now < brightest *. dip_share then t.dipped <- true;
  t.recent <- recent @ [ (at_ms, now) ]

let see_hold t (m : Effects.measurements) =
  Option.iter (fun now -> note t ~at_ms:m.t_ms ~now) (Battle_flash.brightness m);
  t.dipped

type still = { mutable level : float option; mutable since_ms : float }

(* Whether the screen has stood still for [still_ms]: a frame that moves
   further than [still_change] from the level starts it over. *)
let stood s ~at_ms ~now =
  (match s.level with
  | Some level when Float.abs (now -. level) <= still_change -> ()
  | Some _ | None ->
      s.level <- Some now;
      s.since_ms <- at_ms);
  at_ms -. s.since_ms >= float_of_int still_ms

let settled t () =
  let s = { level = None; since_ms = 0. } in
  fun (m : Effects.measurements) ->
    match Battle_flash.brightness m with
    | None -> false
    | Some now ->
        note t ~at_ms:m.t_ms ~now;
        (not t.dipped) && stood s ~at_ms:m.t_ms ~now

let hold_watcher t = Grid_walker.Watch_along.create (see_hold t)

let clear_late t walker ~watch_ms =
  Grid_walker.Leg_walker.clear_late_interrupts ~settled:(settled t) walker
    ~watch_ms
