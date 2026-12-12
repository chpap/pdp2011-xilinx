10 REM point: single strip chart
20 DISPLAY_CLEAR
30 REGION('upper',1)
40 WINDOW('exact',,-1.2,,1.2)
50 I=0
60 I=I+.01
70 X=SIN(I*PI)
80 POINT('move',,X)
90 GO TO 60
