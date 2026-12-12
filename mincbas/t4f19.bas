5 rem horizontal scale ends up at 1.65 instead of 1.5
10 DIM M(1400)
20 FOR I=0 TO 1400
30 M(I)=SIN(I*PI/25)*COS(I*PI/400)
40 NEXT I
50 GRAPH("move",500,,M(0))
60 graph("move",901,,M(500))
