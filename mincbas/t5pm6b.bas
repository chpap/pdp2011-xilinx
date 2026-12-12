5 REM this test shows setting up the pm6666 and then sending it
6 REM queries to reports its configuration
7 REM pm6666 sends 1 line in response to the fnc? query
8 REM 2 for the meac? and bus? query, 3 for inp queries
10 I%=18
20 SEND("inpa;att off;auto off;coupl dc;trglvl 1.5;",I%)
30 SEND("inpb;att off;auto off;coupl dc;trglvl 1.5;",I%)
40 GOSUB 60
50 STOP
60 SEND("id?",I%)
70 RECEIVE(A$,,I%)
80 PRINT "ID? ";A$
90 SEND("fnc?",I%)
100 PRINT "FNC? ";
110 GOSUB 290
120 SEND("meac?",I%)
130 PRINT "MEAC? ";
140 GOSUB 270
150 SEND("inpa?",I%)
160 PRINT "INPA? ";
170 GOSUB 250
180 SEND("inpb?",I%)
190 PRINT "INPB? ";
200 GOSUB 250
210 SEND("bus?",I%)
220 PRINT "BUS? ";
230 GOSUB 270
240 RETURN
250 RECEIVE(A$,,I%)
260 PRINT A$;";";
270 RECEIVE(A$,,I%)
280 PRINT A$;";";
290 RECEIVE(A$,,I%)
300 PRINT A$
310 RETURN
