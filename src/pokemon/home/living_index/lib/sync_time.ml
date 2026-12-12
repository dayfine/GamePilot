type box_move = Whole | Groups of int

type model = {
  launch : float;
  close : float;
  reopen : float;
  first_box : float;
  whole_box : float;
  partial_box : float;
  per_group : float;
  first_save : float;
  first_save_per_box : float;
  second_save : float;
  second_save_per_box : float;
}

let measured =
  {
    launch = 46.3;
    close = 9.7;
    reopen = 14.3;
    first_box = 4.8;
    whole_box = 13.6;
    partial_box = 25.0;
    per_group = 6.3;
    first_save = 18.0;
    first_save_per_box = 0.9;
    second_save = 17.0;
    second_save_per_box = 0.3;
  }

let box_seconds m = function
  | Whole -> m.whole_box
  | Groups groups -> m.partial_box +. (m.per_group *. float_of_int groups)

(* A range reopens the game's boxes between its two saves; every range after
   the first also reopens them from HOME's menu before its deposit. *)
let range_seconds m boxes =
  let count = float_of_int (List.length boxes) in
  m.first_box
  +. List.fold_left (fun sum box -> sum +. box_seconds m box) 0. boxes
  +. m.first_save
  +. (m.first_save_per_box *. count)
  +. m.reopen +. m.second_save
  +. (m.second_save_per_box *. count)

let session m ranges =
  let between = float_of_int (max 0 (List.length ranges - 1)) in
  List.fold_left
    (fun sum range -> sum +. range_seconds m range)
    (m.launch +. m.close +. (m.reopen *. between))
    ranges
