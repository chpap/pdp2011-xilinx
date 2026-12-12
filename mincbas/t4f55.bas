5 rem graph exactly as in book
10 DIM M(1400)
20 FOR I=0 TO 1400
30 M(I)=SIN(I*PI/25)*COS(I*PI/400)
40 NEXT I
45 WINDOW(,0,-1,511,1)
50 GRAPH(,511,,M(0))
60 pause(5)
70 hline(,1.00)
80 erase_graph("-all,hline",,1.00)
