5 REM this test shows sending the id? query to the device (PM6666)
10 I%=18
20 SEND("id?",I%)
30 RECEIVE(A$,,I%)
40 PRINT "ID? ";A$
50 END
