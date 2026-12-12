5 rem this graph looks wrong and its tempting to fix
6 rem the height of the vlines; however, read the note
7 rem at the bottom of page 31, book 4.
10 DIM C1(199),X1(199),F1(10),Y1(199),Z1(199)
20 FOR I=0 TO 199
30 Z1(I)=I
40 Y1(I)=SIN(I*PI/50)
50 C1(I)=COS(I*PI/50)
60 X1(I)=LOG10(I+1)
70 NEXT I
80 GRAPH("grid,vlines",,,Y1(0))
