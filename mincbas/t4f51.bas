5 REM long mode aka 132 columns doesnt work!
6 REM observe how all labels etc are in the wrong place
9 display_mode("long")
10 DIM X1(199),F1(10),Y1(199)
20 FOR I=0 TO 199
30 Y1(I)=SIN(I*PI/50)
40 X1(I)=LOG10(I+1)
50 NEXT I
60 GRAPH(,,,Y1(0))
