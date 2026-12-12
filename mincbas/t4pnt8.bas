10 REM point: 2 overlapping graphs in opposite direction w brands
20 DISPLAY_CLEAR
30 REGION('upper',1)
40 REGION('upper',2)
50 WINDOW('exact',0,-1.2,511,1.2)
60 WINDOW('exact',0,-1.2,511,1.2,2)
70 C=4/(512-10)
80 I=0
90 X=0
100 I=I+C
110 X=X+1
120 IF X<=511 THEN  GO TO 140
130 X=0
140 Y=SIN(I*PI)
150 Y2=COS(I*PI)
160 O1$=""
170 O2$=""
180 IF ABS(Y)<.01 THEN O1$="brand"
190 IF ABS(Y2)<.01 THEN O2$="brand"
200 POINT(O1$,X,Y)
210 POINT(O2$,511-X,Y2,2)
220 GO TO 100
