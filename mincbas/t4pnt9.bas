10 REM graph and point combined in the same display
20 DIM X1(199),F1(10),Y1(199)
30 FOR I=0 TO 199
40 Y1(I)=SIN(I*PI/50)
50 X1(I)=LOG10(I+1)
60 NEXT I
70 GRAPH(,,,Y1(0))
80 FOR I=0 TO 199
90 X=I+.5
100 REM note x is offset by 0.5 to avoid overlapping the slots graph used
110 Y=COS(I*PI/50)
120 POINT(,X,Y)
130 NEXT I
