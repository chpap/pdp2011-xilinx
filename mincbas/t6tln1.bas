10 FOR I=0 TO 15
20 TEST_LINE(I,C%)
30 IF C%>0 THEN PRINT "line ";I;" set"
40 NEXT I
50 TEST_LINE(,C%)
60 IF C%>0 THEN PRINT "at least one line set"
70 IF C%<=0 THEN PRINT "no lines set"
