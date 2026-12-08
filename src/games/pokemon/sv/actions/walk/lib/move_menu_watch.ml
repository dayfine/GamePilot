(* The count restarts when the menu goes, not at the battle menu: an A left
   over from one turn's move menu can take the next turn's Fight before the
   battle menu is read. *)

type t = { since : float option; seen : float }

let gap_ms = 2_000
let limit_ms = 8_000
let empty = { since = None; seen = 0. }

let observe t ~now ~on_moves =
  let gone = now -. t.seen >= float_of_int gap_ms in
  let since =
    match t.since with
    | None when on_moves -> Some now
    | Some _ when (not on_moves) && gone -> None
    | since -> since
  in
  { since; seen = (if on_moves then now else t.seen) }

let stuck t ~now ~on_moves =
  match t.since with
  | Some since when on_moves -> now -. since >= float_of_int limit_ms
  | _ -> false
