5 rem book shows graph range -1.25 to 1.25
6 rem actual range -1.0 to 1.0
10 DIM X1(199),F1(10),Y1(199)
20 FOR I=0 TO 199
30 Y1(I)=SIN(I*PI/50)
40 X1(I)=LOG10(I+1)
50 NEXT I
60 GRAPH(,,,Y1(0))
