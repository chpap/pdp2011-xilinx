5 rem directly control the vt105 terminal to display all
6 rem 512 graph columns. Lines 131 and 132 add points to
7 rem show col 0 and col 511
10 PRINT CHR$(27);"1A#";
20 PRINT "I0";
30 PRINT "H  ";
40 PRINT "B";
50 I=0
60 J=0
70 IF J=0 THEN PRINT "+*";
80 IF J=1 THEN PRINT "**";
90 J=J+1
100 IF J<2 THEN  GO TO 120
110 J=0
120 I=I+1
130 IF I<=512 THEN  GO TO 70
131 PRINT "H  B++";
132 PRINT "H??B++";
140 PRINT CHR$(27);"2";
