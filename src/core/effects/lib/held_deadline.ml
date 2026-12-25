let after_hold ~held t = function
  | starts, deadline when held -> (t :: starts, deadline)
  | [ since ], deadline -> ([], Option.map (fun d -> d +. (t -. since)) deadline)
  | _ :: outer, deadline -> (outer, deadline)
  | [], deadline -> ([], deadline)
