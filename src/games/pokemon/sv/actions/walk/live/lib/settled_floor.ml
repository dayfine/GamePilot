module Floor = Sv_readers.Floor_underfoot

type other = { since_ms : float; last_ms : float }
type t = { floor : Floor.floor; other : other option }

let start = { floor = Grass; other = None }
let floor t = t.floor
let settle_ms = 1_000.

let saw t ~t_ms read =
  match read with
  | Some floor when floor <> t.floor -> (
      match t.other with
      | Some { last_ms; _ } when t_ms -. last_ms >= settle_ms ->
          { t with other = Some { since_ms = t_ms; last_ms = t_ms } }
      | Some { since_ms; _ } when t_ms -. since_ms >= settle_ms ->
          { floor; other = None }
      | Some other -> { t with other = Some { other with last_ms = t_ms } }
      | None -> { t with other = Some { since_ms = t_ms; last_ms = t_ms } })
  | Some _ | None -> { t with other = None }
