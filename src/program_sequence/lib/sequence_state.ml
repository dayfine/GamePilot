module F = Json_field
module E = Sequence_expand

let ( let* ) = Result.bind
let ( let+ ) = F.( let+ )

type step_status =
  | Pending
  | Running
  | Passed
  | Failed of string
  | Skipped
  | Stopped
  | Done_by_hand

type step_record = {
  index : int;
  iteration : int;
  program : string;
  series_id : string;
  status : step_status;
}

type t = {
  seq_id : string;
  sequence_id : string;
  title : string;
  steps : step_record list;
  abandoned : bool;
}

let series_id ~seq_id ~step_index = Printf.sprintf "%s-%d" seq_id step_index

let init ~seq_id (exp : E.expanded) =
  let steps =
    List.map
      (fun (s : E.expanded_step) ->
        {
          index = s.index;
          iteration = s.iteration;
          program = s.program;
          series_id = series_id ~seq_id ~step_index:s.index;
          status = Pending;
        })
      exp.steps
  in
  {
    seq_id;
    sequence_id = exp.sequence_id;
    title = exp.title;
    steps;
    abandoned = false;
  }

let mark_step t ~index status =
  let steps =
    List.map (fun r -> if r.index = index then { r with status } else r) t.steps
  in
  { t with steps }

let mark_done_by_hand t ~step =
  if List.exists (fun r -> r.index = step) t.steps then
    Ok (mark_step t ~index:step Done_by_hand)
  else
    Error
      (Printf.sprintf "step %d is out of range (1 to %d)" step
         (List.length t.steps))

let abandon t = { t with abandoned = true }
let is_done = function Passed | Done_by_hand -> true | _ -> false

let resume_point t =
  if t.abandoned then None
  else
    match List.find_opt (fun r -> not (is_done r.status)) t.steps with
    | Some r -> Some r.index
    | None -> None

let status_to_fields = function
  | Pending -> [ ("status", `String "pending") ]
  | Running -> [ ("status", `String "running") ]
  | Passed -> [ ("status", `String "passed") ]
  | Failed reason ->
      [ ("status", `String "failed"); ("reason", `String reason) ]
  | Skipped -> [ ("status", `String "skipped") ]
  | Stopped -> [ ("status", `String "stopped") ]
  | Done_by_hand -> [ ("status", `String "done_by_hand") ]

let status_of_obj ~where obj =
  let* s = F.string ~where "status" obj in
  match s with
  | "pending" -> Ok Pending
  | "running" -> Ok Running
  | "passed" -> Ok Passed
  | "skipped" -> Ok Skipped
  | "stopped" -> Ok Stopped
  | "done_by_hand" -> Ok Done_by_hand
  | "failed" ->
      let+ reason = F.string_opt ~where "reason" obj in
      Failed (Option.value ~default:"" reason)
  | other -> F.error "%sunknown status %S" where other

let step_to_json r =
  `Assoc
    ([
       ("index", `Int r.index);
       ("iteration", `Int r.iteration);
       ("program", `String r.program);
       ("series_id", `String r.series_id);
     ]
    @ status_to_fields r.status)

let step_of_json ~where obj =
  let* status = status_of_obj ~where obj in
  let* series_id = F.string ~where "series_id" obj in
  let* program = F.string ~where "program" obj in
  let* iteration = F.int ~where "iteration" obj in
  let+ index = F.int ~where "index" obj in
  { index; iteration; program; series_id; status }

let to_json t =
  `Assoc
    [
      ("seq_id", `String t.seq_id);
      ("sequence_id", `String t.sequence_id);
      ("title", `String t.title);
      ("abandoned", `Bool t.abandoned);
      ("steps", `List (List.map step_to_json t.steps));
    ]

let of_json json =
  let where = "sequence_state: " in
  let* top = F.as_object where json in
  let* seq_id = F.string ~where "seq_id" top in
  let* sequence_id = F.string ~where "sequence_id" top in
  let* title = F.string ~where "title" top in
  let* abandoned = F.bool_or ~where ~default:false "abandoned" top in
  let+ steps = F.records ~where "steps" top step_of_json in
  { seq_id; sequence_id; title; steps; abandoned }
