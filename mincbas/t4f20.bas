5 rem graph exactly as in book
10 DIM X1(199),F1(10),Y1(199)
20 FOR I=0 TO 199
30 Y1(I)=SIN(I*PI/50)
40 X1(I)=LOG10(I+1)
50 NEXT I
60 GRAPH("shade,lines,brands",50,X1(0),Y1(0))
