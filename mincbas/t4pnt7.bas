10 REM point: 2 overlapping graphs in opposite direction
11 REM note that shading doesnt really work
20 DISPLAY_CLEAR
30 REGION('upper',1)
40 REGION('upper',2)
50 WINDOW('exact',0,-1.2,511,1.2)
60 WINDOW('exact',0,-1.2,511,1.2,2)
70 C=4/(512-10)
80 I=0
90 SHADE(,.3)
100 SHADE(,-.3,2)
110 X=0
120 I=I+C
130 X=X+1
140 IF X<=511 THEN  GO TO 160
150 X=0
160 Y=SIN(I*PI)
170 Y2=COS(I*PI)
180 POINT(,X,Y)
190 POINT(,511-X,Y2,2)
200 GO TO 120
