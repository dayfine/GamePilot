let at_share share values =
  let sorted = Array.of_list values in
  Array.sort Float.compare sorted;
  match Array.length sorted with
  | 0 -> None
  | n ->
      let place = share *. float_of_int (n - 1) in
      let below = int_of_float place in
      let above = Int.min (below + 1) (n - 1) in
      let part = place -. float_of_int below in
      Some (sorted.(below) +. (part *. (sorted.(above) -. sorted.(below))))

let median values = at_share 0.5 values
