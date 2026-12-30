---- MODULE Queue ----
EXTENDS Naturals
CONSTANT Limit
VARIABLES waiting, active, held, attempt, draining, restored
vars == <<waiting,active,held,attempt,draining,restored>>
Init == /\ waiting=0 /\ active=FALSE /\ held=FALSE /\ attempt=0
        /\ draining=FALSE /\ restored=FALSE
Submit == /\ ~draining /\ ~held /\ waiting < Limit /\ ~restored
          /\ waiting'=waiting+1
          /\ UNCHANGED <<active,held,attempt,draining,restored>>
Claim == /\ ~draining /\ ~held /\ ~active /\ waiting>0 /\ attempt<2
         /\ waiting'=waiting-1 /\ active'=TRUE /\ attempt'=attempt+1
         /\ UNCHANGED <<held,draining,restored>>
Restart == /\ active /\ active'=FALSE /\ held'=TRUE
           /\ UNCHANGED <<waiting,attempt,draining,restored>>
Finish == /\ active /\ active'=FALSE /\ attempt'=0
          /\ UNCHANGED <<waiting,held,draining,restored>>
Drain == /\ ~draining /\ draining'=TRUE /\ UNCHANGED <<waiting,active,held,attempt,restored>>
Resume == /\ draining /\ ~restored /\ ~held /\ draining'=FALSE
          /\ UNCHANGED <<waiting,active,held,attempt,restored>>
Restore == /\ ~restored /\ restored'=TRUE /\ draining'=TRUE /\ active'=FALSE
           /\ held'=(waiting>0 \/ active \/ held) /\ waiting'=0 /\ UNCHANGED attempt
Abandon == /\ held /\ held'=FALSE /\ attempt'=0
           /\ UNCHANGED <<waiting,active,draining,restored>>
Cancel == /\ waiting>0 /\ waiting'=waiting-1
          /\ UNCHANGED <<active,held,attempt,draining,restored>>
Retry == /\ waiting<Limit /\ held /\ ~restored /\ attempt<2
         /\ waiting'=waiting+1 /\ held'=FALSE
         /\ UNCHANGED <<active,attempt,draining,restored>>
Next == Cancel \/ Submit \/ Claim \/ Restart \/ Finish \/ Drain \/ Resume \/ Restore \/ Abandon \/ Retry \/ UNCHANGED vars
Bound == waiting <= Limit
Fencing == /\ ~(active /\ held) /\ (restored => (draining /\ ~active /\ waiting=0)) /\ attempt<=2
====
