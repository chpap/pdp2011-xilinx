10 REM dual_move: dual strip chart
20 DISPLAY_CLEAR
30 REGION("upper",1)
40 REGION("lower",2)
50 WINDOW("exact",,-1.2,,1.2)
60 WINDOW("exact",,-1.2,,1.2,2)
70 I=0
80 I=I+.01
90 X=SIN(I*PI)
100 DUAL_MOVE("distance",1,1,X,X)
110 GO TO 80
