5 REMark
10 dim e1(199,1)
20 for i=0 to 199
30 e1(i,0)=log10(i+1)
40 e1(i,1)=sin(i*pi/50)
50 next i
60 graph("exact,lines,shade",,e1(0,0),e1(0,1),2,0)
