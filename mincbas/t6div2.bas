5 rem this test combines din_mask with din_event; input will occur
6 rem on any change, but only unmasked bits will be read
10 DIM S%(2)
15 DIN_MASK(3)
20 DIN_EVENT
30 din('continuous',S%(),2)
40 WAIT_FOR_DATA(S%(),Q)
45 P=S%(Q)
50 SCAN_BIT(R,P)
60 PRINT R;
62 IF P<>0 GO TO 50
64 PRINT
70 GO TO 40
