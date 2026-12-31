---- MODULE Guide ----
EXTENDS Naturals
\* One guided canary. ID 0 is unset, 1 and 2 represent distinct possible jobs.
VARIABLES phase, pinned, lookup, sends, queried, result, evidence
vars == <<phase, pinned, lookup, sends, queried, result, evidence>>
Init == /\ phase = "start" /\ pinned = 0 /\ lookup = "none" /\ sends = 0 /\ queried = 0
        /\ result = "none" /\ evidence = "none"

\* Only a matching origin, enrollment and available canary admit a new request.
Preflight(ready) ==
    /\ phase = "start"
    /\ phase' = IF ready THEN "select" ELSE "stop"
    /\ UNCHANGED <<pinned, lookup, sends, queried, result, evidence>>

CheckID ==
    /\ phase = "select" /\ pinned' \in {1, 2}
    /\ lookup' \in {"unknown_job", "collision", "lost"}
    /\ phase' = IF lookup' = "unknown_job" THEN "prepared" ELSE "stop"
    /\ UNCHANGED <<sends, queried, result, evidence>>

Submit ==
    /\ phase = "prepared" /\ phase' \in {"pending", "unknown", "stop"}
    /\ sends' = sends + 1
    /\ UNCHANGED <<pinned, lookup, queried, result, evidence>>

\* A crash may even occur between saving the request and sending it.
Recover ==
    /\ phase \in {"prepared", "pending", "checking"} /\ phase' = "unknown"
    /\ UNCHANGED <<pinned, lookup, sends, queried, result, evidence>>

Status ==
    /\ phase \in {"pending", "unknown"} /\ queried' = pinned
    /\ result' \in {"waiting", "lost", "missing", "held", "imported", "changed", "wrongID", "failed", "succeeded"}
    /\ sends = 0 => result' \in {"lost", "missing", "changed"}
    /\ phase' = CASE result' = "waiting" -> "pending"
                   [] result' = "lost" -> "unknown"
                   [] result' = "succeeded" -> "checking"
                   [] OTHER -> "stop"
    /\ UNCHANGED <<pinned, lookup, sends, evidence>>

Verify ==
    /\ phase = "checking"
    /\ evidence' \in {"altered", "wrongTests", "historical", "wrongID", "wrongOrigin", "changedEpoch", "lost", "valid"}
    /\ phase' = IF evidence' = "valid" THEN "verified" ELSE "stop"
    /\ UNCHANGED <<pinned, lookup, sends, queried, result>>

Next == (\E ready \in BOOLEAN: Preflight(ready)) \/ CheckID \/ Submit \/ Recover \/ Status \/ Verify \/ UNCHANGED vars
Once == /\ sends <= 1 /\ (sends > 0 => pinned # 0 /\ lookup = "unknown_job")
SameRequest == queried = 0 \/ (queried = pinned /\ pinned # 0)
Verified == phase = "verified" =>
    /\ sends = 1 /\ queried # 0 /\ result = "succeeded" /\ evidence = "valid"
====
