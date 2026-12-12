1 rem This program tries to show the extreme addressable points
2 rem in the graph. In theory, there should be 512, ie 0..511
3 rem however, it appears as if only 0..510 are actually displayed
4 rem see statement 60; no point such as set by line 60 is visible
5 rem need to confirm this on a real terminal!
10 DIM X(512)
20 FOR I=0 TO 512
30 X(I)=I/512
40 NEXT I
50 X(0)=.6
51 X(1)=.5
52 X(2)=.6
60 X(511)=.6
61 X(510)=.5
62 X(509)=.5
69 WINDOW(,0,0,511,1)
70 GRAPH("-grid",511,,X(0))
