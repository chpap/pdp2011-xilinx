5 rem this test shows serial poll interaction with the pm6666
6 rem and how to get one measurement every 10 seconds exactly
7 rem compare output to previous test
10 I%=18
20 SRQ_SUBROUTINE(90)
30 SEND("inpa;att off;auto off;coupl dc;trglvl 1.5;",I%)
40 SEND("frun off",I%)
50 SEND("msr 1",I%)
60 TRIGGER_INSTR(I%)
70 PAUSE(10)
80 GO TO 60
90 REM this is the serial poll subroutine
100 SERIAL_POLL(S1%,S2%,I%)
110 RECEIVE(A$,,I%)
120 PRINT CLK$;" ";A$
130 RETURN
140 SRQ_SUBROUTINE
150 END
