5 rem the range is not the same as in the book
6 rem to make it the same, change y1(100) to
7 rem y1(99) below
10 DIM C1(199),X1(199),F1(10),Y1(199),Z1(199)
20 FOR I=0 TO 199
30 Z1(I)=I
40 Y1(I)=SIN(I*PI/50)
50 C1(I)=COS(I*PI/50)
60 X1(I)=LOG10(I+1)
70 NEXT I
80 GRAPH("lines,brands",20,,Y1(100),,,2)
