5 rem exactly as in book
10 display_clear
20 move_cursor(2,10)
30 char_mode("-b,-r,-f,-u")
40 print "NORMAL CHARACTERS"
50 move_cursor(5,10)
60 char_mode("r")
70 print "REVERSE VIDEO"
80 move_cursor(8,10)
90 char_mode("-r,b")
100 print "BOLDFACE"
110 move_cursor(11,10)
120 char_mode("-b,u")
130 print "UNDERLINED"
140 move_cursor(14,10)
150 char_mode("-u,f")
160 print "FLASHING"
170 move_cursor(17,10)
180 char_mode("-f,r,b")
190 print "REVERSE BOLDFACE"
200 move_cursor(20,10)
210 char_mode("-b,u")
220 print "REVERSE UNDERLINED"
230 move_cursor(23,10)
240 char_mode("-u,f")
250 print "REVERSE FLASHING"
260 move_cursor(2,40)
270 char_mode("b,-r,-f,u")
280 print "UNDERLINED BOLDFACE"
290 move_cursor(5,40)
300 char_mode("f,-b")
310 print "UNDERLINED FLASHING"
320 move_cursor(8,40)
330 char_mode("b,-u")
340 print "FLASHING BOLDFACE"
350 move_cursor(11,40)
360 char_mode("u")
370 print "UNDERLINED FLASHING BOLDFACE"
380 move_cursor(14,40)
390 char_mode("r,-u")
400 print "REVERSE FLASHING BOLDFACE"
410 move_cursor(17,40)
420 char_mode("-f,u")
430 print "REVERSE UNDERLINED BOLDFACE"
440 move_cursor(20,40)
450 char_mode("-b,f")
460 print "REVERSE UNDERLINED FLASHING"
470 move_cursor(23,40)
480 char_mode("b")
490 print "REVERSE UNDERLINED FLASHING BOLDFACE"
500 char_mode("-b,-r,-f,-u")
510 pause(30)
520 move_cursor(20,1)
530 end
