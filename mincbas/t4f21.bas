5 rem graph exactly as in book
10 DIM Y(200)
20 FOR I=1 TO 200 STEP 2
30 Y(I-1)=SIN(I*PI/100)
40 Y(I)=COS(I*PI/100)
50 NEXT I
60 REGION("upper",1)
70 REGION("lower",2)
80 GRAPH("shade,lines,brands",100,,Y(0),2,,1)
90 GRAPH("shade,lines,brands",100,,Y(1),2,,2)
100 LABEL("bold","Sine Wave","Graph 1",1)
110 LABEL("bold","Cosine Wave","Graph 2",2)
