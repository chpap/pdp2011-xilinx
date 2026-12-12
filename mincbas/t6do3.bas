5 REM write values from an array
10 DIM A(256)
20 FOR I=0 TO 256
30 A(I)=I
40 NEXT I
50 DOUT(,A(),256,.1)
60 DOUT(,A(),256,.01)
