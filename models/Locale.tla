---- MODULE Locale ----
VARIABLES section, link, opened
Sections == {"flow","start","guide","tutorial","top","unknown"}
Destination(s) == IF s="unknown" THEN "top" ELSE s
Init == /\ section="tutorial" /\ link="tutorial" /\ opened="none"
Navigate(s) == /\ opened="none" /\ section'=s /\ link'=Destination(s) /\ UNCHANGED opened
Switch == /\ opened="none" /\ opened'=link /\ UNCHANGED <<section,link>>
Next == (\E s \in Sections: Navigate(s)) \/ Switch \/ UNCHANGED <<section,link,opened>>
RightSection == opened="none" \/ opened=Destination(section)
====
