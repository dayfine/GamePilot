type sight = { bales : bool; bales_far : bool; falling : bool; mat_near : bool }

let nothing =
  { bales = false; bales_far = false; falling = false; mat_near = false }

type t = {
  seen : bool;
  seen_far : bool;
  fell : bool;
  gone_looks : int;
  unseen_north : int;
  facing_north : bool;
}

let start =
  {
    seen = false;
    seen_far = false;
    fell = false;
    gone_looks = 0;
    unseen_north = 0;
    facing_north = false;
  }

let north = 0.

(* A hold that moved less than this did not turn the player. *)
let moving_ms = 100.

let moved t ~heading_deg ~moved_ms =
  { t with facing_north = heading_deg = north && moved_ms >= moving_ms }

let note t s =
  let any = s.bales || s.bales_far in
  {
    t with
    seen = t.seen || s.bales;
    seen_far = t.seen_far || any;
    fell = t.fell || s.falling;
    gone_looks = (if (not s.bales) && s.mat_near then t.gone_looks + 1 else 0);
    unseen_north =
      (if any then 0
       else if t.seen_far && t.facing_north then t.unseen_north + 1
       else t.unseen_north);
  }

let gone_looks_to_end = 2
let unseen_north_to_end = 24

let ended t ~wool_left =
  if t.fell then Some "the bales fell (their cutscene)"
  else if wool_left then None
  else if t.seen && t.gone_looks >= gone_looks_to_end then
    Some "the bales are gone, the mat in view"
  else if t.seen_far && t.unseen_north >= unseen_north_to_end then
    Some
      (Printf.sprintf "the bales have not shown in %d looks north"
         t.unseen_north)
  else None
