---- MODULE Session ----
VARIABLES phase, initialized, notified, dispatched
vars == <<phase,initialized,notified,dispatched>>
Init == /\ phase="new" /\ initialized=FALSE /\ notified=FALSE /\ dispatched=FALSE
Initialize == /\ phase="new" /\ phase'="negotiating" /\ initialized'=TRUE
              /\ UNCHANGED <<notified,dispatched>>
Notify == /\ phase="negotiating" /\ phase'="ready" /\ notified'=TRUE
          /\ UNCHANGED <<initialized,dispatched>>
Call == /\ phase="ready" /\ dispatched'=TRUE
        /\ UNCHANGED <<phase,initialized,notified>>
Next == Initialize \/ Notify \/ Call \/ UNCHANGED vars
Negotiated == dispatched => (initialized /\ notified /\ phase="ready")
====
