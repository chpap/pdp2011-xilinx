1 rem This program tries to show the extreme addressable points
2 rem in the graph. In theory, there should be 512, ie 0..511
3 rem however, it appears as if only 0..510 are actually displayed
4 rem see statement 46; no point appears at value .45
5 rem need to confirm this on a real terminal!
10 DIM X(512)
20 FOR I=0 TO 510 STEP 2
30 X(I)=.5
31 X(I+1)=.6
40 NEXT I
45 X(0)=.55
46 X(511)=.45
47 X(510)=.65
48 X(509)=.55
50 WINDOW("exact",0,0,511,1)
60 GRAPH("-grid",511,,X(0))
