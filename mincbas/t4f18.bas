5 rem graph exactly as in book
10 DIM M(1400)
20 FOR I=0 TO 1400
30 M(I)=SIN(I*PI/25)*COS(I*PI/400)
40 NEXT I
50 GRAPH("move",500,,M(0))
