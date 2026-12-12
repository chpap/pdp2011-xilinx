5 rem this test shows the use of din_event; each change
6 rem on any of the input lines will cause input to happen
10 DIM S%(2)
20 DIN_EVENT
30 din('continuous',S%(),2)
40 WAIT_FOR_DATA(S%(),Q)
45 P=S%(Q)
50 SCAN_BIT(R,P)
60 PRINT R;
62 IF P<>0 GO TO 50
64 PRINT
70 GO TO 40
