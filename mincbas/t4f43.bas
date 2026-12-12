5 rem graph exactly as in book
10 DIM X(255),Y(255)
20 FOR I=0 TO 255
30 X(I)=LOG10(I+1)
40 Y(I)=SIN(I*PI/50)*COS(I*PI/200)
50 NEXT I
60 GRAPH(,,X(0),Y(0))
70 REMark 35th point will be marked with a reverse cross
75 X1=X(34) \ Y1=Y(34)
80 MAP_TO_TEXT(X1,Y1,R,C)
90 PUT_SYMBOL("bold,reverse,cross",R,C)
100 REMark print values from array
110 MOVE_CURSOR(R,C+2)
120 PRINT "X = ";X1;", Y = ";Y1
130 REMark return to scrolling area
140 MOVE_CURSOR
