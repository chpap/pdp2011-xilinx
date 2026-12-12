5 REM this test shows time stamping, note that the din statement waits
6 REM two seconds, so the samples will be slightly more than two seconds
7 REM apart
10 START_TIME('line')
20 DIM S%(2)
30 DIN('time',S%(),2,2)
40 dout(,S%(0))
50 dout(,S%(1),,,1)
60 make_time(,S%(0),R)
70 PRINT R,S%(1)
80 GO TO 30
