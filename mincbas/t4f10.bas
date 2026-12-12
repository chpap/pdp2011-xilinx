5 rem the resulting graph looks exactly like the book
6 rem the visible-invisible switch seems pointless
7 rem though, as it doesnt affect the shading.
8 rem should it though? but how?
10 DIM C1(199),X1(199),F1(10),Y1(199),Z1(199)
20 FOR I=0 TO 199
30 Z1(I)=I
40 Y1(I)=SIN(I*PI/50)
50 C1(I)=COS(I*PI/50)
60 X1(I)=LOG10(I+1)
70 NEXT I
80 REGION("upper",1)
90 REGION("lower",2)
100 graph("shade,lines",30,,Y1(0))
110 graph("brands,shade",30,,Y1(0),,,2)
120 view("invisible",2)
