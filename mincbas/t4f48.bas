5 rem seems to work ok, except the grid disappears
6 rem after the move starts moving
10 open "t4f48" as file #2
20 dim #2,d(4000)
30 display_clear
40 htext("bold,flash",10,35,"Filling Virtual Array File")
50 for i=0 to 4000
60 d(i)=sin(i*pi/200)*cos(i*pi/125)
70 next i
80 window("exact",0,-1,500,1)
90 grid
100 for i=0 to 4000
110 point("move,units",i,d(i))
120 next i
130 label("bold","Virtual Array File",CLK$)
140 close #2
150 end
