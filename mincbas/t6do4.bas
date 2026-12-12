5 REM using the line clock for dout
10 DIM A(256)
20 FOR I=0 TO 256
30 A(I)=I
40 NEXT I
50 DOUT('line',A(),256,1)
