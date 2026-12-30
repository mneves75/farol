---- MODULE Feedback ----
EXTENDS Naturals
VARIABLES latest, pending, armed, visible
vars == <<latest,pending,armed,visible>>
Init == /\ latest=0 /\ pending={} /\ armed=0 /\ visible=0
Click == /\ latest<2 /\ latest'=latest+1 /\ pending'=pending \cup {latest+1}
         /\ UNCHANGED <<armed,visible>>
Complete(i) == /\ i \in pending /\ pending'=pending \ {i}
               /\ UNCHANGED latest
               /\ IF i=latest
                  THEN /\ armed'=i /\ visible'=i
                  ELSE UNCHANGED <<armed,visible>>
Expire(i) == /\ armed=i /\ armed'=0 /\ visible'=0 /\ UNCHANGED <<latest,pending>>
Next == Click \/ (\E i \in 1..2: Complete(i) \/ Expire(i)) \/ UNCHANGED vars
LatestVisible == /\ armed=visible /\ visible<=latest
                 /\ (latest=2 /\ 2 \notin pending => visible # 1)
====
