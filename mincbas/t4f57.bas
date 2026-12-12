5 REM graph exactly as in book
10 DIM M(400)
20 FOR I=0 TO 400
30 M(I)=SIN(I*PI/25)*COS(I*PI/400)
40 NEXT I
50 GRAPH("shade,lines",100,,M(0))
