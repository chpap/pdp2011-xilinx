5 rem top graph, see t4f6
6 rem bottom graph exactly as in book
10 DIM X1(199),F1(10),Y1(199)
20 FOR I=0 TO 199
30 Y1(I)=SIN(I*PI/50)
40 X1(I)=LOG10(I+1)
50 NEXT I
60 REGION("upper",1)
70 REGION("lower",2)
80 GRAPH(,,,Y1(0))
90 GRAPH("brands,shade,lines",30,,Y1(0),,.5,2)
