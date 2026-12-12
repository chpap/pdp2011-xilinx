10 REM point: 2 overlapping graphs in opposite direction
20 DISPLAY_CLEAR
30 REGION('upper',1)
40 REGION('upper',2)
50 WINDOW('exact',0,-1.2,511,1.2)
60 WINDOW('exact',0,-1.2,511,1.2,2)
65 C=4/(512-10)
70 I=0
80 X=0
90 I=I+C
100 X=X+1
110 IF X<=511 THEN  GO TO 130
120 X=0
130 Y=SIN(I*PI)
140 Y2=COS(I*PI)
150 POINT(,X,Y)
160 POINT(,511-X,Y2,2)
170 GO TO 90
