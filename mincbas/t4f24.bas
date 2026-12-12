5 rem as in book except for y scaling
10 DIM X1(199),F1(10),Y1(199)
20 FOR I=0 TO 199
30 Y1(I)=SIN(I*PI/50)
40 X1(I)=LOG10(I+1)
50 NEXT I
60 F1(0)=2
70 GRAPH("index",,X1(5),Y1(5),,,,F1(0))
80 DISPLAY_CLEAR
90 PRINT "index count : ";F1(0)
100 PRINT "x coordinate: ";X1(5+F1(1))
110 PRINT "y coordinate: ";Y1(5+F1(1))
120 PRINT "x coordinate: ";X1(5+F1(2))
130 PRINT "y coordinate: ";Y1(5+F1(2))
