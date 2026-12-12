10 REM dual_move: dual strip chart w shading
11 REM note how the ticks are using graphic elements
12 REM note also the cursor positioning for all other grid elements
13 REM even though none are actually active
20 DISPLAY_CLEAR
30 REGION("upper",1)
40 REGION("lower",2)
50 WINDOW("exact",,-1.2,,1.2)
60 SHADE(,0)
70 WINDOW("exact",,-1.2,,1.2,2)
80 SHADE(,0,2)
90 I=0
100 I=I+.01
110 X=SIN(I*PI)
120 Y=COS(I*PI)
121 GRID("-h,-v,t,-u")
130 DUAL_MOVE("distance",1,1,X,Y)
140 GO TO 100
