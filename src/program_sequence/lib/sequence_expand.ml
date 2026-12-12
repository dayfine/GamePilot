module F = Sequence_format
module R = Program_registry

let ( let* ) = Result.bind

type expanded_step = {
  index : int;
  iteration : int;
  total_iterations : int;
  vars : (string * string) list;
  program : string;
  options : (string * string) list;
  always : bool;
}

type expanded = {
  sequence_id : string;
  title : string;
  on_failure : F.on_failure;
  steps : expanded_step list;
}

let unique_ordered xs =
  let rec go seen acc = function
    | [] -> List.rev acc
    | x :: rest ->
        if List.mem x seen then go seen acc rest
        else go (x :: seen) (x :: acc) rest
  in
  go [] [] xs

let values_for_var (seq : F.t) var =
  seq.for_each |> List.filter_map (List.assoc_opt var) |> unique_ordered

let make_some_of (d : F.option_decl) vals : Run_options.declared =
  { key = d.key; value = Some_of vals; presence = Optional; doc = d.doc }

let own_option_decl seq (d : F.option_decl) :
    (Run_options.declared, string) result =
  match values_for_var seq d.selects with
  | [] ->
      Error
        (Printf.sprintf "sequence %s: option %s selects unknown var %S" seq.id
           d.key d.selects)
  | vals -> Ok (make_some_of d vals)

let repeat_key = "repeat"
let max_repeat = 100

let repeat_decl : Run_options.declared =
  {
    key = repeat_key;
    value = Int_range (1, max_repeat);
    presence = Default "1";
    doc = "times to repeat the selected iterations";
  }

let own_option_decls seq =
  let rec go acc = function
    | [] -> Ok (List.rev (repeat_decl :: acc))
    | d :: rest ->
        let* decl = own_option_decl seq d in
        go (decl :: acc) rest
  in
  go [] seq.options

let step_fixed_keys (seq : F.t) =
  List.concat_map (fun (s : F.step_spec) -> List.map fst s.options) seq.steps
  |> unique_ordered

let add_decl ~blocked acc (d : Run_options.declared) =
  let already =
    List.exists (fun (x : Run_options.declared) -> x.key = d.key) acc
  in
  if List.mem d.key blocked || already then acc else acc @ [ d ]

let add_step_decls ~blocked acc (s : F.step_spec) =
  match R.find s.program with
  | None -> acc
  | Some p -> List.fold_left (add_decl ~blocked) acc p.options

let step_program_decls (seq : F.t) =
  let fixed = step_fixed_keys seq in
  let own_keys =
    repeat_key :: List.map (fun (d : F.option_decl) -> d.key) seq.options
  in
  List.fold_left (add_step_decls ~blocked:(fixed @ own_keys)) [] seq.steps

let declared_options seq =
  let* own = own_option_decls seq in
  Ok (own @ step_program_decls seq)

let program_declares program_id key =
  match R.find program_id with
  | None -> false
  | Some p ->
      List.exists (fun (d : Run_options.declared) -> d.key = key) p.options

let check_passthrough (seq : F.t) (key, _) =
  let fixed_in_step =
    List.exists
      (fun (s : F.step_spec) -> List.mem_assoc key s.options)
      seq.steps
  in
  let any_declares =
    List.exists
      (fun (s : F.step_spec) -> program_declares s.program key)
      seq.steps
  in
  if fixed_in_step then
    Error
      (Printf.sprintf "--options %s: already set by a step in sequence %s" key
         seq.id)
  else if not any_declares then
    Error
      (Printf.sprintf
         "--options %s: neither an option of sequence %s nor of any of its \
          steps"
         key seq.id)
  else Ok ()

let check_duplicate_keys pairs =
  let rec go seen = function
    | [] -> Ok ()
    | (k, _) :: rest ->
        if List.mem k seen then Error ("--options " ^ k ^ " is given twice")
        else go (k :: seen) rest
  in
  go [] pairs

let split_options (seq : F.t) pairs =
  let own_keys =
    repeat_key :: List.map (fun (d : F.option_decl) -> d.key) seq.options
  in
  List.partition (fun (k, _) -> List.mem k own_keys) pairs

let replace_one acc (k, v) =
  let needle = "{" ^ k ^ "}" in
  let nlen = String.length needle in
  let len = String.length acc in
  let buf = Buffer.create len in
  let rec loop i =
    if i > len - nlen then Buffer.add_substring buf acc i (len - i)
    else if String.sub acc i nlen = needle then (
      Buffer.add_string buf v;
      loop (i + nlen))
    else (
      Buffer.add_char buf acc.[i];
      loop (i + 1))
  in
  loop 0;
  Buffer.contents buf

let substitute vars text = List.fold_left replace_one text vars

let row_matches_select own_opts (d : F.option_decl) row =
  match Run_options.list own_opts d.key with
  | None -> true
  | Some chosen -> (
      match List.assoc_opt d.selects row with
      | Some v -> List.mem v chosen
      | None -> false)

let filter_iterations (seq : F.t) own_opts =
  match seq.for_each with
  | [] -> [ [] ]
  | rows ->
      List.filter
        (fun row ->
          List.for_all (fun d -> row_matches_select own_opts d row) seq.options)
        rows

let expand_step ~index ~iteration ~total_iterations ~vars ~passthrough
    (s : F.step_spec) =
  let base = List.map (fun (k, v) -> (k, substitute vars v)) s.options in
  let extra =
    List.filter (fun (k, _) -> program_declares s.program k) passthrough
  in
  {
    index;
    iteration;
    total_iterations;
    vars;
    program = s.program;
    options = base @ extra;
    always = s.always;
  }

let expand_iteration ~next_idx ~total_iterations ~passthrough (seq : F.t)
    (iter_zero, vars) =
  let iteration = iter_zero + 1 in
  List.map
    (fun s ->
      incr next_idx;
      expand_step ~index:!next_idx ~iteration ~total_iterations ~vars
        ~passthrough s)
    seq.steps

let expand_all (seq : F.t) iterations passthrough =
  let total_iterations = List.length iterations in
  let next_idx = ref 0 in
  let indexed = List.mapi (fun i row -> (i, row)) iterations in
  let steps =
    List.concat_map
      (expand_iteration ~next_idx ~total_iterations ~passthrough seq)
      indexed
  in
  {
    sequence_id = seq.id;
    title = seq.title;
    on_failure = seq.on_failure;
    steps;
  }

let repeat_list n xs =
  let rec go acc k = if k <= 0 then acc else go (xs @ acc) (k - 1) in
  go [] n

let expand seq ~options =
  let* () = check_duplicate_keys options in
  let* own_decls = own_option_decls seq in
  let own_pairs, passthrough = split_options seq options in
  let* own_opts = Run_options.check own_decls own_pairs in
  let* () =
    List.fold_left
      (fun acc p -> Result.bind acc (fun () -> check_passthrough seq p))
      (Ok ()) passthrough
  in
  let repeat = Option.value (Run_options.int own_opts repeat_key) ~default:1 in
  let iterations = filter_iterations seq own_opts |> repeat_list repeat in
  if iterations = [] then
    Error ("sequence " ^ seq.id ^ ": no for_each iterations match the options")
  else Ok (expand_all seq iterations passthrough)
