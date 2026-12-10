(* tm_case.c [GetTMNumberAndMoveString] prints a TM as "No" (8 pixels in the
   small font), CLEAR 1, two digits (5 each) and a space (5); an HM from
   CLEAR_TO 18 with one digit, so its name starts 18 - 5 = 13 pixels further
   right. *)
let hm_shift = 13
let tm_count = 50

let hm_row i : Text_lines.t =
  let tm = Text_lines.tm_case_row i in
  {
    tm with
    id = Printf.sprintf "hm_case.%d" i;
    left = tm.left + hm_shift;
    width = tm.width - hm_shift;
  }

let lines moves i =
  let names = Tm_moves.names moves in
  [
    (Text_lines.tm_case_row i, List.filteri (fun k _ -> k < tm_count) names);
    (hm_row i, List.filteri (fun k _ -> k >= tm_count) names);
  ]

let picked m (line, names) =
  match Line_reading.pick line names m with
  | Read { text; _ } -> Some text
  | No_match _ -> None

let pick moves i m = List.find_map (picked m) (lines moves i)
