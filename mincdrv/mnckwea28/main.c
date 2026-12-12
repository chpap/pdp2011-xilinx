

//
// Copyright (c) 2008-2025 Sytse van Slooten
//
// Permission is hereby granted to any person obtaining a copy of these VHDL source files and
// other language source files and associated documentation files ("the materials") to use
// these materials solely for personal, non-commercial purposes.
// You are also granted permission to make changes to the materials, on the condition that this
// copyright notice is retained unchanged.
//
// The materials are distributed in the hope that they will be useful, but WITHOUT ANY WARRANTY;
// without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//


#include <math.h>

#include <avr/io.h>
#include <avr/interrupt.h>
#include <avr/sleep.h>
#include <avr/cpufunc.h>
#include <avr/wdt.h>

#define CLK_PER 8000000ul
#define TIMEBASE_VALUE ((uint8_t) ceil(CLK_PER*0.000001))
#define TCBPULSELEN 37                                        // about 5 usec

// pa7 : st1 (led, output to fpga)
// pa6 : ovf (input from fpga)
// pa5 : ovfled (led)
// pa4 : st2vf (mode input: st2 variable/fixed)
// pa3 : ovfpulse (output on ovf bnc)
// pa2 : st2pulse (output on st2out bnc)
// pa1 : st1out (input from fpga)
// pa0 : clk (input from crystal osc)

// pc3 : st1lh (mode input: st1 low/high)
// pc2 : st1vf (mode input: st1 variable/fixed)
// pc1 : st1lf (mode input: st1 level/frequency)
// pc0 : st1pulse (output on st1out bnc)

// pd7 : cblc (led + signal)
// pd6 : st1h (high input to st1 comparator)
// pd5 : st2l (st2 pot level, low input to st2 comparator)
// pd4 : st2h (high input to st2 comparator)
// pd3 : st2out (input from fpga)
// pd2 : st2 (led, output to fpga)
// pd1 : st2lh (mode input: st2 low/high)
// pd0 : st2l (st1 pot level, low input to st1 comparator)

// pf7 : updi
// pf6 : st2lf (mode input: st2 level/frequency)
// pf1 : st2outled
// pf0 : st1outled


// the real time clock uses the internal 32kHz prescaled by 64, which
// means that the periodic interrupt runs at 512Hz. The internal 32kHz
// is not very precise, but it is only used for the front panel led
// timing.


#define PRESCALE (64)
#define UPDATE_INTERVAL_ONESEC (32768/PRESCALE)
#define UPDATE_INTERVAL_FAST (UPDATE_INTERVAL_ONESEC/32)
#define MAX_LED_COUNT (UPDATE_INTERVAL_ONESEC/8)
#define LED_DUTY (2)

static volatile uint16_t cblc_count = 0;
static volatile uint16_t led_st1out_count = 0;
static volatile uint16_t led_st2out_count = 0;
static volatile uint16_t led_clkovf_count = 0;

static volatile uint16_t pot1 = 0;
static volatile uint16_t pot2 = 0;

static uint8_t st1lf = 0;
static uint8_t st1vf = 0;
static uint8_t st1lh = 0;
static uint8_t st2lf = 0;
static uint8_t st2vf = 0;
static uint8_t st2lh = 0;

static uint8_t st1lfu = 0;
static uint8_t st1vfu = 0;
static uint8_t st1lhu = 0;
static uint8_t st2lfu = 0;
static uint8_t st2vfu = 0;
static uint8_t st2lhu = 0;


//void led_cblc_blink() { if (!cblc_count) cblc_count = MAX_LED_COUNT; }
void led_st1out_blink() { if (!led_st1out_count) led_st1out_count = MAX_LED_COUNT; }
void led_st2out_blink() { if (!led_st2out_count) led_st2out_count = MAX_LED_COUNT; }
void led_clkovf_blink() { if (!led_clkovf_count) led_clkovf_count = MAX_LED_COUNT; }

void led_cblc(uint8_t on) { if (on) PORTD.OUTSET=128; else PORTD.OUTCLR=128; }
void led_st1out(uint8_t on) { if (on) PORTF.OUTSET=1; else PORTF.OUTCLR=1; }
void led_st2out(uint8_t on) { if (on) PORTF.OUTSET=2; else PORTF.OUTCLR=2; }
void led_clkovf(uint8_t on) { if (on) PORTA.OUTSET=32; else PORTA.OUTCLR=32; }

// periodic interrupt
// manage status leds

ISR(RTC_PIT_vect)
{
   RTC.PITINTFLAGS = RTC_PI_bm;

   if (cblc_count > 0) {
      cblc_count--;
   } else if (cblc_count == 0) {
      cblc_count = UPDATE_INTERVAL_ONESEC;
   }
   led_cblc(cblc_count >= UPDATE_INTERVAL_ONESEC - (UPDATE_INTERVAL_ONESEC/2));

   if (led_st1out_count > 0) {
      led_st1out_count--;
   }
   led_st1out(led_st1out_count >= MAX_LED_COUNT - (MAX_LED_COUNT/LED_DUTY));

   if (led_st2out_count > 0) {
      led_st2out_count--;
   }
   led_st2out(led_st2out_count >= MAX_LED_COUNT - (MAX_LED_COUNT/LED_DUTY));

   if (led_clkovf_count > 0) {
      led_clkovf_count--;
   }
   led_clkovf(led_clkovf_count >= MAX_LED_COUNT - (MAX_LED_COUNT/LED_DUTY));
}


// TCA interrupts
// the TCA are used for the frequency generator modes, and the interrupt is
// used to calculate the new period from the pot meter setting.

ISR(TCA0_OVF_vect)
{
   uint16_t t;

   TCA0.SINGLE.INTFLAGS = TCA_SINGLE_OVF_bm;

   if (st1lf == 1 && st1vf == 0) {
      t=65535-pot1*16;
      if (t > 200) {
         TCA0.SINGLE.PER=t;
      } else {
         TCA0.SINGLE.PER=200;
      }
   }
}

ISR(TCA1_OVF_vect)
{
   uint16_t t;

   TCA1.SINGLE.INTFLAGS = TCA_SINGLE_OVF_bm;

   if (st2lf == 1 && st2vf == 0) {
      t=65535-pot2*16;
      if (t > 200) {
         TCA1.SINGLE.PER=t;
      } else {
         TCA1.SINGLE.PER=200;
      }
   }
}


// TCB interrupts
// the TCB are used for generating the st1out, st2out, and ovf pulses, and the
// interrupts are used to update the associated blinkenlights (which will be
// serviced by the rtc pit interrupt in turn).

ISR(TCB0_INT_vect)
{
   TCB0.INTFLAGS = TCB0.INTFLAGS;
   led_st2out_blink();
}

ISR(TCB1_INT_vect)
{
   TCB1.INTFLAGS = TCB1.INTFLAGS;
   led_clkovf_blink();
}

ISR(TCB2_INT_vect)
{
   TCB2.INTFLAGS = TCB2.INTFLAGS;
   led_st1out_blink();
}


// ADC interrupts
// the adc is used to read the pot meters for the variable frequency mode

ISR(ADC0_RESRDY_vect)
{
   ADC0.INTFLAGS = ADC0.INTFLAGS; //ADC_RESRDY_bm;

   if (ADC0.MUXPOS == ADC_MUXPOS_AIN0_gc) {
      pot1 = ADC0.RESULT;
      ADC0.MUXPOS = ADC_MUXPOS_AIN5_gc;
      ADC0.MUXNEG = ADC_MUXNEG_GND_gc;
      ADC0.COMMAND = ADC_MODE_SINGLE_12BIT_gc | ADC_START_IMMEDIATE_gc;
   } else if (ADC0.MUXPOS == ADC_MUXPOS_AIN5_gc) {
      pot2 = ADC0.RESULT;
      ADC0.MUXPOS = ADC_MUXPOS_AIN0_gc;
      ADC0.MUXNEG = ADC_MUXNEG_GND_gc;
      ADC0.COMMAND = ADC_MODE_SINGLE_12BIT_gc | ADC_START_IMMEDIATE_gc;
   } else {
      ADC0.MUXPOS = ADC_MUXPOS_AIN5_gc;
      ADC0.MUXNEG = ADC_MUXNEG_GND_gc;
   }
}

ISR(ADC0_SAMPRDY_vect) {
   ADC0.INTFLAGS = ADC_SAMPRDY_bm;
}


int main(void)
{
   uint32_t i;

   // disable all pins for input
   PORTA.PINCONFIG = PORT_ISC_INPUT_DISABLE_gc;
   PORTA.PINCTRLUPD = 0xFF;
   PORTC.PINCTRLUPD = 0xFF;
   PORTD.PINCTRLUPD = 0xFF;
   PORTF.PINCTRLUPD = 0xFF;

   // set up pd7 for front panel cblc led
   PORTD.DIRSET = 128;
   PORTD.OUTSET = 128;
   // set up pf0 for front panel st1out led
   PORTF.DIRSET = 1;
   PORTF.OUTSET = 1;
   // set up pf1 for front panel st2out led
   PORTF.DIRSET = 2;
   PORTF.OUTSET = 2;
   // set up pa5 for front panel clkovf led
   PORTA.DIRSET = 32;
   PORTA.OUTSET = 32;
   // set up pa7 for front panel st1 led
   PORTA.DIRSET = 128;
   PORTA.OUTSET = 128;
   // set up pd2 for front panel st2 led
   PORTD.DIRSET = 4;
   PORTD.OUTSET = 4;

   // pause for a bit to show that we're initializing
   for (i=0; i<500000; i++) ;

   // clear the leds
   PORTD.OUTCLR = 128;
   PORTF.OUTCLR = 1;
   PORTF.OUTCLR = 2;
   PORTA.OUTCLR = 32;
   PORTA.OUTCLR = 128;
   PORTD.OUTCLR = 4;

   // enable mode setting related pins for input, and trigger interrupts on any change

   PORTC.PIN1CTRL = PORT_PULLUPEN_bm;                 // st1 lvl/freq
   PORTC.PIN2CTRL = PORT_PULLUPEN_bm;                 // st1 var/fix
   PORTC.PIN3CTRL = PORT_PULLUPEN_bm;                 // st1 low/high
   PORTF.PIN6CTRL = PORT_PULLUPEN_bm;                 // st2 lvl/freq
   PORTA.PIN4CTRL = PORT_PULLUPEN_bm;                 // st2 var/fix
   PORTD.PIN1CTRL = PORT_PULLUPEN_bm;                 // st2 low/high

   st1lf= (PORTC.IN & 0x02) ? 0 : 1;
   st1vf= (PORTC.IN & 0x04) ? 0 : 1;
   st1lh= (PORTC.IN & 0x08) ? 0 : 1;
   st2lf= (PORTF.IN & 0x40) ? 0 : 1;
   st2vf= (PORTA.IN & 0x10) ? 0 : 1;
   st2lh= (PORTD.IN & 0x02) ? 0 : 1;

   // external hf clock
   ccp_write_io((uint8_t *) &CLKCTRL.XOSCHFCTRLA, CLKCTRL_SELHF_EXTCLK_gc | CLKCTRL_ENABLE_bm);            // enable pin for external clock
   ccp_write_io((uint8_t *) &CLKCTRL.MCLKCTRLB, 0);                                                        // disable prescaler
   ccp_write_io((uint8_t *) &CLKCTRL.MCLKCTRLA, CLKCTRL_CLKSEL_EXTCLK_gc);
//   ccp_write_io((uint8_t *) &CLKCTRL.MCLKCTRLA, CLKCTRL_CLKSEL_EXTCLK_gc | CLKCTRL_CLKOUT_bm);           // enable this line to output clock on pin 1/PA7
   while (1) {
      if ((CLKCTRL.MCLKSTATUS & CLKCTRL_SOSC_bm) == 0) break;
   }
   // set mclktimebase for adc
   CLKCTRL.MCLKTIMEBASE = TIMEBASE_VALUE;

   // portmux - assign alternate pin positions
   PORTMUX.EVSYSROUTEA = PORTMUX_EVOUTA_ALT1_gc;                     // evouta on pa7

   // set up real time clock interrupt
   RTC.CLKSEL = RTC_CLKSEL_OSC32K_gc;
   RTC.PITINTCTRL = RTC_PI_bm;
   RTC.PITCTRLA = RTC_PERIOD_CYC64_gc | RTC_PITEN_bm;

   // set up vref
   VREF.ACREF = VREF_REFSEL_VDD_gc;

   // set up ac0: input pos pd6(p3), neg pd0(n1) or dacref
   if (st1lf == 0) {
      if (st1vf == 0) {
         AC0.MUXCTRL = AC_INITVAL_LOW_gc | AC_MUXPOS_AINP3_gc | AC_MUXNEG_AINN1_gc;
      } else {
         AC0.DACREF = 0x7f;
         AC0.MUXCTRL = AC_INITVAL_LOW_gc | AC_MUXPOS_AINP3_gc | AC_MUXNEG_DACREF_gc;
      }
      AC0.CTRLB = AC_WINSEL_DISABLED_gc;
      AC0.CTRLA = AC_RUNSTDBY_bm | AC_POWER_PROFILE1_gc | AC_HYSMODE_LARGE_gc | AC_ENABLE_bm;
      // set up event system : connect ac0 out to pa7 : st1
      EVSYS.CHANNEL0 = EVSYS_CHANNEL_AC0_OUT_gc;
      EVSYS.USEREVSYSEVOUTA = EVSYS_USER_CHANNEL0_gc;
   }

   // set up ac1: input pos pd4(p2), neg pd5(n0) or dacref
   if (st2lf == 0) {
      if (st2vf == 0) {
         AC1.MUXCTRL = AC_INITVAL_LOW_gc | AC_MUXPOS_AINP2_gc | AC_MUXNEG_AINN0_gc;
      } else {
         AC1.DACREF = 0x7f;
         AC1.MUXCTRL = AC_INITVAL_LOW_gc | AC_MUXPOS_AINP2_gc | AC_MUXNEG_DACREF_gc;
      }
      AC1.CTRLB = AC_WINSEL_DISABLED_gc;
      AC1.CTRLA = AC_RUNSTDBY_bm | AC_POWER_PROFILE1_gc | AC_HYSMODE_LARGE_gc | AC_ENABLE_bm;
      // set up event system : connect ac1 out to pd2 : st2
      EVSYS.CHANNEL1 = EVSYS_CHANNEL_AC1_OUT_gc;
      EVSYS.USEREVSYSEVOUTD = EVSYS_USER_CHANNEL1_gc;
   }

   // set up tcb2, pc0 for st1out output pulse
   PORTC.DIRSET = 1;
   PORTC.OUTCLR = 1;
   TCB2.CCMP = TCBPULSELEN;
   TCB2.CNT = TCB2.CCMP;
   TCB2.INTCTRL = TCB_OVF_bm | TCB_CAPT_bm;
   TCB2.CTRLB = TCB_ASYNC_bm | TCB_CCMPEN_bm | TCB_CNTMODE_SINGLE_gc;
   TCB2.EVCTRL = TCB_CAPTEI_bm;
   TCB2.CTRLA = TCB_RUNSTDBY_bm | TCB_CLKSEL_DIV1_gc | TCB_ENABLE_bm;

   // set up tcb0, pa2 for st2out output pulse
   PORTA.DIRSET = 4;
   PORTA.OUTCLR = 4;
   TCB0.CCMP = TCBPULSELEN;
   TCB0.CNT = TCB0.CCMP;
   TCB0.INTCTRL = TCB_OVF_bm | TCB_CAPT_bm;
   TCB0.CTRLB = TCB_ASYNC_bm | TCB_CCMPEN_bm | TCB_CNTMODE_SINGLE_gc;
   TCB0.EVCTRL = TCB_CAPTEI_bm;
   TCB0.CTRLA = TCB_RUNSTDBY_bm | TCB_CLKSEL_DIV1_gc | TCB_ENABLE_bm;

   // set up tcb1, pa3 for clkovf output pulse
   PORTA.DIRSET = 8;
   PORTA.OUTCLR = 8;
   TCB1.CCMP = TCBPULSELEN;
   TCB1.CNT = TCB1.CCMP;
   TCB1.INTCTRL = TCB_OVF_bm | TCB_CAPT_bm;
   TCB1.CTRLB = TCB_ASYNC_bm | TCB_CCMPEN_bm | TCB_CNTMODE_SINGLE_gc;
   TCB1.EVCTRL = TCB_CAPTEI_bm;
   TCB1.CTRLA = TCB_RUNSTDBY_bm | TCB_CLKSEL_DIV1_gc | TCB_ENABLE_bm;

   // set up pa1 for st1out input
   PORTA.PIN1CTRL = 0;
   PORTA.EVGENCTRLA = PORT_EVGEN0SEL_PIN1_gc;
   // set up event system : connect channel 2 to tcb2
   EVSYS.CHANNEL2 = EVSYS_CHANNEL_PORTA_EV0_gc;
   EVSYS.USERTCB2CAPT = EVSYS_USER_CHANNEL2_gc;

   // set up pd3 for st2out input
   PORTD.PIN3CTRL = 0;
   PORTD.EVGENCTRLA = PORT_EVGEN0SEL_PIN3_gc;
   // set up event system : connect channel 3 to tcb0
   EVSYS.CHANNEL3 = EVSYS_CHANNEL_PORTD_EV0_gc;
   EVSYS.USERTCB0CAPT = EVSYS_USER_CHANNEL3_gc;

   // set up pa6 for clkovf input
   PORTA.PIN6CTRL = 0;
   PORTA.EVGENCTRLA = PORT_EVGEN1SEL_PIN6_gc | PORT_EVGEN0SEL_PIN1_gc;
   // set up event system : connect channel 4 to tcb1
   EVSYS.CHANNEL4 = EVSYS_CHANNEL_PORTA_EV1_gc;
   EVSYS.USERTCB1CAPT = EVSYS_USER_CHANNEL4_gc;

   // set up the adc to read potentiometer values
   // configure adc
   // running the adc implies that the ac won't work properly - it'll glitch.
   if ((st1lf == 1 && st1vf == 0) || (st2lf == 1 && st2vf == 0)) {
      ADC0.CTRLA = ADC_RUNSTDBY_bm | ADC_ENABLE_bm;
      ADC0.CTRLB = ADC_PRESC_DIV64_gc;
      ADC0.CTRLC = ADC_REFSEL_VDD_gc;
      ADC0.CTRLE = 25;                          // SAMPDUR, check for a more reasonable value? FIXME
      ADC0.MUXPOS = ADC_MUXPOS_AIN0_gc;
      ADC0.MUXNEG = ADC_MUXNEG_GND_gc;
      ADC0.INTCTRL = ADC_RESRDY_bm;
      ADC0.COMMAND = ADC_MODE_SINGLE_12BIT_gc | ADC_START_IMMEDIATE_gc;
   }

   // set up tca0 for frequency generation
   if (st1lf == 1) {
      TCA0.SINGLE.CTRLB = TCA_SINGLE_CMP0EN_bm | TCA_SINGLE_WGMODE_SINGLESLOPE_gc;
      if (st1vf == 0) {
         if (st1lh == 0) {
            TCA0.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV1024_gc | TCA_SINGLE_ENABLE_bm;
         } else {
            TCA0.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV256_gc | TCA_SINGLE_ENABLE_bm;
         }
      } else {
         if (st1lh == 0) {
            TCA0.SINGLE.PER = 31249;  // should be 1Hz
            TCA0.SINGLE.CTRLB = TCA_SINGLE_CMP0EN_bm | TCA_SINGLE_WGMODE_SINGLESLOPE_gc;
            TCA0.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV256_gc | TCA_SINGLE_ENABLE_bm;
         } else {
            TCA0.SINGLE.PER = 624;    // should be 50Hz
            TCA0.SINGLE.CTRLB = TCA_SINGLE_CMP0EN_bm | TCA_SINGLE_WGMODE_SINGLESLOPE_gc;
            TCA0.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV256_gc | TCA_SINGLE_ENABLE_bm;
         }
      }
      TCA0.SINGLE.INTCTRL = TCA_SINGLE_OVF_bm;
      // set up event system : connect tca0 out to pa7 : st1
      EVSYS.CHANNEL0 = EVSYS_CHANNEL_TCA0_CMP0_LCMP0_gc;
      EVSYS.USEREVSYSEVOUTA = EVSYS_USER_CHANNEL0_gc;
   }

   // set up tca1 for frequency generation
   if (st2lf == 1) {
      TCA1.SINGLE.CTRLB = TCA_SINGLE_CMP0EN_bm | TCA_SINGLE_WGMODE_SINGLESLOPE_gc;
      if (st2vf == 0) {
         if (st2lh == 0) {
            TCA1.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV1024_gc | TCA_SINGLE_ENABLE_bm;
         } else {
            TCA1.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV256_gc | TCA_SINGLE_ENABLE_bm;
         }
      } else {
         if (st2lh == 0) {
            TCA1.SINGLE.PER = 31249;  // should be 1Hz
            TCA1.SINGLE.CTRLB = TCA_SINGLE_CMP0EN_bm | TCA_SINGLE_WGMODE_SINGLESLOPE_gc;
            TCA1.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV256_gc | TCA_SINGLE_ENABLE_bm;
         } else {
            TCA1.SINGLE.PER = 624;    // should be 50Hz
            TCA1.SINGLE.CTRLB = TCA_SINGLE_CMP0EN_bm | TCA_SINGLE_WGMODE_SINGLESLOPE_gc;
            TCA1.SINGLE.CTRLA = TCA_SINGLE_RUNSTDBY_bm | TCA_SINGLE_CLKSEL_DIV256_gc | TCA_SINGLE_ENABLE_bm;
         }
      }
      TCA1.SINGLE.INTCTRL = TCA_SINGLE_OVF_bm;
      // set up event system : connect ac1 out to pd2 : st2
      EVSYS.CHANNEL1 = EVSYS_CHANNEL_TCA1_CMP0_LCMP0_gc;
      EVSYS.USEREVSYSEVOUTD = EVSYS_USER_CHANNEL1_gc;
   }

   // power down mode
   SLPCTRL.CTRLA=SLPCTRL_SMODE_PDOWN_gc;

   // setup watchdog
   ccp_write_io((uint8_t *) &WDT.CTRLA, WDT_PERIOD_1KCLK_gc);

   // enable interrupts
   sei();

   // wait for interrupts
   while (1) {
      sleep_cpu();
      wdt_reset();
      st1lfu = (PORTC.IN & 0x02) ? 0 : 1;
      st1vfu = (PORTC.IN & 0x04) ? 0 : 1;
      st1lhu = (PORTC.IN & 0x08) ? 0 : 1;
      st2lfu = (PORTF.IN & 0x40) ? 0 : 1;
      st2vfu = (PORTA.IN & 0x10) ? 0 : 1;
      st2lhu = (PORTD.IN & 0x02) ? 0 : 1;
      if (st1lf != st1lfu || st1vf != st1vfu || st1lh != st1lhu || st2lf != st2lfu || st2vf != st2vfu || st2lh != st2lhu) {
         while (1);
      }
   }
}


