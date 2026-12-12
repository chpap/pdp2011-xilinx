
#ifndef INCL_APP_SPITASK_H
#define INCL_APP_SPITASK_H

void spislave_handler_task(void* pvParameters);

extern uint64_t noof_spitrx;
extern uint64_t noof_recvtrx;
extern uint64_t noof_xmittrx;
extern uint64_t noof_bothtrx;
extern uint64_t noof_nomagik;
extern uint64_t noof_shortsleep;
extern uint64_t noof_longsleep;

extern uint64_t noof_recvbytes;
extern uint64_t noof_xmitbytes;

#endif

