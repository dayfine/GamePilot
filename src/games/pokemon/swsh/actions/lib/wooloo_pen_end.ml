type t = {
  seen : bool;
  gone_looks : int;
  unseen_north : int;
  facing_north : bool;
}

let start =
  { seen = false; gone_looks = 0; unseen_north = 0; facing_north = false }

let north = 0.

(* A hold that moved less than this did not turn the player. *)
let moving_ms = 100.

let moved t ~heading_deg ~moved_ms =
  { t with facing_north = heading_deg = north && moved_ms >= moving_ms }

let note t ~bales ~mat_near =
  if bales then { t with seen = true; gone_looks = 0; unseen_north = 0 }
  else
    {
      t with
      gone_looks = (if mat_near then t.gone_looks + 1 else 0);
      unseen_north =
        (if t.seen && t.facing_north then t.unseen_north + 1 else t.unseen_north);
    }

let gone_looks_to_end = 2
let unseen_north_to_end = 24

let ended t =
  if not t.seen then None
  else if t.gone_looks >= gone_looks_to_end then
    Some "the bales are gone, the mat in view"
  else if t.unseen_north >= unseen_north_to_end then
    Some
      (Printf.sprintf "the bales have not shown in %d looks north"
         t.unseen_north)
  else None
