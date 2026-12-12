5 REM the maximum number of arguments is 20; hence we need two statements
10 TEST_LISTENERS(C,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19)
20 IF C<>0 GO TO 70
30 TEST_LISTENERS(C,20,21,22,23,24,25,26,27,28,29,30)
40 IF C<>0 GO TO 70
50 PRINT "no listers present"
60 GO TO 80
70 PRINT "at least one listener present"
80 END
