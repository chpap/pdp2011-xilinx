5 rem graph exactly as in book
10 DIM Z1(199)
20 FOR I=1 TO 199
30 Z1(I)=SIN(I*PI/420)
40 NEXT I
50 GRAPH("exact",,,Z1(1))
