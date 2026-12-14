---- MODULE FrameStreamRecord ----
(*
  Concurrency model for FrameStream recording setup:
    daemon/src/frame_stream.cpp (FrameStream::FrameStream, record_to,
                                 work -> record / report_record)
    daemon/src/server.cpp       (Server::Server)

  Fixed = FALSE reproduces the data race where Server constructs FrameStream
  (spawning worker_) and then mutates `record_` via record_to() without holding
  `mutex_` while worker_ reads `record_` in report_record().

  Fixed = TRUE models initializing `record_` before spawning worker_.
*)
EXTENDS Naturals

CONSTANT Fixed

VARIABLES
  main_pc,      \* "init" | "constructed" | "writing_record" | "done"
  worker_pc,    \* "not_started" | "idle" | "reading_record"
  record_set    \* FALSE | TRUE

vars == <<main_pc, worker_pc, record_set>>

Init ==
  /\ main_pc = "init"
  /\ worker_pc = "not_started"
  /\ record_set = FALSE

MainConstruct ==
  /\ main_pc = "init"
  /\ IF Fixed THEN
       /\ record_set' = TRUE
       /\ main_pc' = "done"
       /\ worker_pc' = "idle"
     ELSE
       /\ record_set' = FALSE
       /\ main_pc' = "constructed"
       /\ worker_pc' = "idle"

MainRecordToEnter ==
  /\ ~Fixed
  /\ main_pc = "constructed"
  /\ main_pc' = "writing_record"
  /\ UNCHANGED <<worker_pc, record_set>>

MainRecordToExit ==
  /\ main_pc = "writing_record"
  /\ record_set' = TRUE
  /\ main_pc' = "done"
  /\ UNCHANGED worker_pc

WorkerReadEnter ==
  /\ worker_pc = "idle"
  /\ worker_pc' = "reading_record"
  /\ UNCHANGED <<main_pc, record_set>>

WorkerReadExit ==
  /\ worker_pc = "reading_record"
  /\ worker_pc' = "idle"
  /\ UNCHANGED <<main_pc, record_set>>

Next ==
  \/ MainConstruct
  \/ MainRecordToEnter
  \/ MainRecordToExit
  \/ WorkerReadEnter
  \/ WorkerReadExit

Spec == Init /\ [][Next]_vars

\* Concurrent unsynchronized write and read of `record_` is C++ UB.
NoDataRace ==
  ~(main_pc = "writing_record" /\ worker_pc = "reading_record")

====
