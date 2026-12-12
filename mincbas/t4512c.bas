1 rem This program tries to show the extreme addressable points
2 rem in the graph. Compare to tt512b, and observe that line 60
3 rem follows the theory that there's an off-by-one error in the
4 rem scaling. Note how the dots in the center of the graph run
5 rem together, proving that this theory is wrong.
6 rem need to confirm this on a real terminal!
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
60 GRAPH("-grid",512,,X(0))
