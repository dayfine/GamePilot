module D = Grid_geometry.Direction

type game_steps = { step : D.t -> bool option; wait : unit -> unit }

let max_steps = 80

(* The rows of column 11: under the machine's corner, beside the desk, and
   where the player waits. *)
type row = Corner | Beside | Waiting

(* The step out of a row, and the row it leads to: [up] once the player comes
   from {!Waiting}. *)
let next ~up = function
  | Waiting -> (D.North, Beside)
  | Beside when up -> (D.North, Corner)
  | Beside -> (D.South, Waiting)
  | Corner -> (D.South, Beside)

let hold steps =
  let rec go row ~up left =
    let direction, onto = next ~up row in
    if left = 0 then false
    else
      match steps.step direction with
      | None -> false
      | Some true -> go onto ~up:(row = Waiting) (left - 1)
      | Some false when row = Beside && up -> true
      | Some false ->
          steps.wait ();
          go row ~up (left - 1)
  in
  go Beside ~up:false max_steps
