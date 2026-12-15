---- MODULE ViewBackendResize ----
(*
  State-machine model for dynamic frame resize/crop vs subscribed probes:
    daemon/src/view_backend.cpp     (ViewBackend::next_frame)
    daemon/src/server.cpp           (Server::send_probe_results)
    daemon/src/probe_evaluation.cpp (evaluate_probe)

  RemapOnResize = FALSE reproduces the crash/misalignment where probes keep
  pixel rects mapped at subscribe time after ViewBackend shrinks or grows the
  frame.

  RemapOnResize = TRUE models remapping a client's probes whenever the frame
  dimensions differ from the dimensions they were mapped against.
*)
EXTENDS Naturals

CONSTANT RemapOnResize

Widths == {960, 1280, 1920}

VARIABLES
  frame_w,
  subscribed,
  probe_mapped_w,
  probe_right,
  crashed,
  wrong_coords

vars == <<frame_w, subscribed, probe_mapped_w, probe_right, crashed, wrong_coords>>

Init ==
  /\ frame_w = 1920
  /\ subscribed = FALSE
  /\ probe_mapped_w = 0
  /\ probe_right = 0
  /\ crashed = FALSE
  /\ wrong_coords = FALSE

ClientSubscribe ==
  /\ ~subscribed
  /\ subscribed' = TRUE
  /\ probe_mapped_w' = frame_w
  /\ probe_right' = frame_w
  /\ UNCHANGED <<frame_w, crashed, wrong_coords>>

ViewBackendResize ==
  \E w \in Widths :
    /\ w # frame_w
    /\ frame_w' = w
    /\ UNCHANGED <<subscribed, probe_mapped_w, probe_right, crashed, wrong_coords>>

ServerEvaluateProbe ==
  /\ subscribed
  /\ IF RemapOnResize /\ probe_mapped_w # frame_w THEN
       /\ probe_mapped_w' = frame_w
       /\ probe_right' = frame_w
       /\ crashed' = FALSE
       /\ wrong_coords' = FALSE
     ELSE
       /\ crashed' = (probe_right > frame_w)
       /\ wrong_coords' = (probe_right < frame_w)
       /\ UNCHANGED <<probe_mapped_w, probe_right>>
  /\ UNCHANGED <<frame_w, subscribed>>

Next ==
  \/ ClientSubscribe
  \/ ViewBackendResize
  \/ ServerEvaluateProbe

Spec == Init /\ [][Next]_vars

NoOpenCVCrash == ~crashed
NoSilentMisalignment == ~wrong_coords

====
