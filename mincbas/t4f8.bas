5 rem both graphs exactly as in book
10 DIM C1(199),X1(199),F1(10),Y1(199),Z1(199)
20 FOR I=0 TO 199
30 Z1(I)=I
40 Y1(I)=SIN(I*PI/50)
50 C1(I)=COS(I*PI/50)
60 X1(I)=LOG10(I+1)
70 NEXT I
80 REGION("upper",1)
90 REGION("lower",2)
100 GRAPH("shade,lines",30,,Y1(0))
110 GRAPH("brands,shade,lines",30,,Y1(0),,.5,2)
