5 REM this test shows dout doesn't take the length of the array as default
10 DIM A(256)
20 FOR I=0 TO 256
30 A(I)=I
40 NEXT I
50 DOUT(,A(),,1)
