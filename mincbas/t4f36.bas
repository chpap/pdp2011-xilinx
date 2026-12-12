5 rem graph exactly as in book
6 rem see also f37 in book which more clearly
7 rem shows line before marker
10 DIM X(255),Y(255)
20 FOR I=0 TO 255
30 X(I)=LOG10(I+1)
40 Y(I)=SIN(I*PI/50)*COS(I*PI/200)
50 NEXT I
60 BARGRAPH("shade",10,X(0),Y(0),20,0)
