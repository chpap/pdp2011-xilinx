5 rem graph exactly as in book
10 DIM X(255),Y(255)
20 FOR I=0 TO 255
30 X(I)=LOG10(I+1)
40 Y(I)=SIN(I*PI/50)*COS(I*PI/200)
50 NEXT I
60 GRAPH("lines,brands,shade",,X(0),Y(0),20,0)
