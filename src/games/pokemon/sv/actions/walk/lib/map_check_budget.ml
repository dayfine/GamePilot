(* Twenty of about 7.5 s each, two and a half minutes: passing console walks
   took 1 to 16, save one whose 49 checks all failed to read (six minutes of
   map screens), and a failed walk took 22. *)
let per_walk = 20

type t = { mutable used : int }

let create () = { used = 0 }

(* [repeats]: the checkpoint stops without a reload, so one checkpoint run
   takes at most [per_walk] per walk, not that once per attempt. *)
let spent ~name used =
  Engine_run.Failure.cause ~repeats:true Walk_reads.budget_spent_code
    (Printf.sprintf
       "SV %s: the walk has opened the map %d times, its budget: a walk that \
        needs more is lost."
       name used)

let counted t ~name read_on_map ~around =
  if t.used >= per_walk then Error (spent ~name t.used)
  else (
    t.used <- t.used + 1;
    read_on_map ~around)

let summary t = Printf.sprintf "map checks: %d of %d." t.used per_walk
