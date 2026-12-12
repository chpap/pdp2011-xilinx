5 rem this test demonstrates input on the di module strobe.
6 rem note this requires using wait_for_data etc, a simple
7 rem din statement can not do this for a single sample
10 DIM S%(2)
20 DIN('continuous',S%(),2)
30 WAIT_FOR_DATA(S%(),Q)
40 DOUT(,S%(Q),,,1)
50 PRINT S%(Q)
60 GO TO 30
