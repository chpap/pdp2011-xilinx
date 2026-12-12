5 rem this test shows sending a measure request to the pm6666
6 rem note that the reply may take longer, hence the instr_time_limit
7 rem to set the timeout value to 300 (line) clock ticks, ie 5 seconds
10 I%=18
20 INSTR_TIME_LIMIT(300)
30 SEND("inpa;att off;auto off;coupl dc;trglvl 1.5;",I%)
40 SEND("freq a;",I%)
50 RECEIVE(A$,,I%)
60 PRINT CLK$;" ";A$
70 PAUSE(10)
80 GO TO 40
90 END
