type json = Yojson.Safe.t
type 'a decoded = ('a, string) result

let error fmt = Printf.ksprintf (fun s -> Error s) fmt
let ( let* ) = Result.bind
let ( let+ ) r f = Result.map f r

let map_list f l =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | x :: rest ->
        let* y = f x in
        go (y :: acc) rest
  in
  go [] l

let map_option f = function
  | None -> Ok None
  | Some v ->
      let+ y = f v in
      Some y

let fields what = function
  | `Assoc kv -> Ok kv
  | _ -> error "%s: expected an object" what

let field what name j =
  let* kv = fields what j in
  match List.assoc_opt name kv with
  | Some v -> Ok v
  | None -> error "%s: missing field %S" what name

let field_opt what name j =
  let+ kv = fields what j in
  List.assoc_opt name kv

let to_int what = function
  | `Int i -> Ok i
  | `Float f when Float.is_integer f -> Ok (int_of_float f)
  | _ -> error "%s: expected an integer" what

let to_float what = function
  | `Int i -> Ok (float_of_int i)
  | `Float f -> Ok f
  | _ -> error "%s: expected a number" what

let to_bool what = function
  | `Bool b -> Ok b
  | _ -> error "%s: expected a boolean" what

let to_string what = function
  | `String s -> Ok s
  | _ -> error "%s: expected a string" what

let to_list what = function
  | `List l -> Ok l
  | _ -> error "%s: expected a list" what

let typed_field read what name j =
  let* v = field what name j in
  read (what ^ "." ^ name) v

let optional_field read what name j =
  let* v = field_opt what name j in
  map_option (read (what ^ "." ^ name)) v

let int_field = typed_field to_int
let float_field = typed_field to_float
let string_field = typed_field to_string
let list_field = typed_field to_list

let string_list_field what name j =
  let* l = list_field what name j in
  map_list (to_string (what ^ "." ^ name)) l

let json_of_strings l = `List (List.map (fun s -> `String s) l)

let parse_json s =
  match Yojson.Safe.from_string s with
  | j -> Ok j
  | exception Yojson.Json_error e -> error "bad JSON: %s" e
