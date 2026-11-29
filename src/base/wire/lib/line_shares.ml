open Json_fields

type json = Yojson.Safe.t
type op = Greater | Greater_equal | Less | Less_equal
type comparison = { weights : int * int * int; op : op; value : int }
type test = comparison list

let greater ~r ~g ~b value = { weights = (r, g, b); op = Greater; value }
let at_least ~r ~g ~b value = { weights = (r, g, b); op = Greater_equal; value }

let holds { weights = wr, wg, wb; op; value } (r, g, b) =
  let sum = (wr * r) + (wg * g) + (wb * b) in
  match op with
  | Greater -> sum > value
  | Greater_equal -> sum >= value
  | Less -> sum < value
  | Less_equal -> sum <= value

let passes test pixel = List.for_all (fun c -> holds c pixel) test

let op_of_string what = function
  | ">" -> Ok Greater
  | ">=" -> Ok Greater_equal
  | "<" -> Ok Less
  | "<=" -> Ok Less_equal
  | s -> error "%s: unknown op %S" what s

let string_of_op = function
  | Greater -> ">"
  | Greater_equal -> ">="
  | Less -> "<"
  | Less_equal -> "<="

let weights_of_json what j =
  let* weights = list_field what "weights" j in
  let* weights = map_list (to_int (what ^ ".weights")) weights in
  match weights with
  | [ r; g; b ] -> Ok (r, g, b)
  | _ -> error "%s.weights: expected [r, g, b]" what

(* [weights], then the record's last field first, as the expression this
   replaces read them, so the first error is the same. *)
let comparison_of_json what j =
  let* weights = weights_of_json what j in
  let* value = int_field what "value" j in
  let* op = string_field what "op" j in
  let+ op = op_of_string (what ^ ".op") op in
  { weights; op; value }

let test_of_json what j =
  let* comparisons = to_list what j in
  map_list (comparison_of_json what) comparisons

let json_of_comparison { weights = r, g, b; op; value } =
  `Assoc
    [
      ("weights", `List [ `Int r; `Int g; `Int b ]);
      ("op", `String (string_of_op op));
      ("value", `Int value);
    ]

let json_of_test test = `List (List.map json_of_comparison test)

type t = { rows : float list; columns : float list }

let kind = "core.line_shares@1"

(* [columns] first, as the record expression this replaces read it. *)
let of_json what j =
  let numbers name =
    let* l = list_field what name j in
    map_list (to_float (what ^ "." ^ name)) l
  in
  let* columns = numbers "columns" in
  let+ rows = numbers "rows" in
  { rows; columns }

let floats l = `List (List.map (fun f -> `Float f) l)

let to_json { rows; columns } =
  `Assoc
    [
      ("kind", `String kind); ("rows", floats rows); ("columns", floats columns);
    ]
