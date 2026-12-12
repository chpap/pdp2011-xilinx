5 rem this adds using an external time source to the previous test
10 START_TIME('external')
20 DIM S%(4)
30 DIN('time,continuous',S%(),4)
40 WAIT_FOR_DATA(S%(),Q)
50 DOUT(,S%(Q))
60 DOUT(,S%(Q+1),,,1)
70 MAKE_TIME(,S%(Q),R)
80 PRINT R,S%(Q+1)
90 GO TO 40
