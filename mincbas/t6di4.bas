5 rem this test shows how to take a sample every 2 seconds precisely
10 START_TIME('line')
20 DIM S%(20)
30 DIN('time,continuous',S%(),4,2)
40 WAIT_FOR_DATA(S%(),Q)
50 DOUT(,S%(Q))
60 DOUT(,S%(Q+1),,,1)
70 MAKE_TIME(,S%(Q),R)
80 PRINT R,S%(Q+1)
90 GO TO 40
