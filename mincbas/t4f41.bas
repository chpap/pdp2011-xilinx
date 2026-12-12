5 rem graph exactly as in book
10 DIM X(255),Y(255)
20 FOR I=0 TO 255
30 X(I)=LOG10(I+1)
40 Y(I)=SIN(I*PI/50)*COS(I*PI/200)
50 NEXT I
60 GRAPH(,,X(0),Y(0))
70 LABEL("bold","Base 10 Logarithms","Modulated Sine Wave")
