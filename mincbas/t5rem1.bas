10 IEEE_BUS_CLEAR
20 ALL_INSTR_CLEAR
30 DISABLE_REMOTE
40 TEST_REMOTE(C)
50 PRINT "remote disabled; expected result from test_remote is 0 : ";C
60 ENABLE_REMOTE
70 TEST_REMOTE(C)
80 PRINT "remote enabled : expected result from test_remote is -1: ";C
