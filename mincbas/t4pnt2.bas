10 REM point: single strip chart, shaded
11 REM note the regular dropped line
20 DISPLAY_CLEAR
30 REGION('upper',1)
40 WINDOW('exact',,-1.2,,1.2)
50 SHADE(,0)
60 I=0
70 I=I+.01
80 X=SIN(I*PI)
90 POINT('move',,X)
100 GO TO 70
