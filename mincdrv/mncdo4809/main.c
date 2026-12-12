
//
// Copyright (c) 2008-2024 Sytse van Slooten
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


#include <avr/io.h>
#include <avr/interrupt.h>
#include <avr/sleep.h>

#include <stdio.h>

// the default clock for the atmega4809 is 20MHz divided by 6, so 3.333MHz.
// hence, one millisecond is 3333 cycles for the tcb pulse generators.
const int16_t onemillisecond = 3333;

// the real time clock uses the internal 32kHz prescaled by 64, which
// means that the periodic interrupt runs at 512Hz.

#define PRESCALE (64)
#define UPDATE_INTERVAL_ONESEC (32768/PRESCALE)
#define UPDATE_INTERVAL_FAST (UPDATE_INTERVAL_ONESEC/32)
#define MAX_LED_COUNT (UPDATE_INTERVAL_ONESEC/24)
#define LED_DUTY (2)

// mapping the status leds
//
// starting with the second generation hardware, there are 5 status leds
// the right hand row is numbered s1 - s3 counting upwards
// the left hand row is numbered s4 - s5 counting down. No, it
// makes no sense. This is why these routines have symbolic names
// and hide the hardware implementation from the rest of the code.
//
// s1 (grn) - pe0 | 1 - blink on strobe signal (transmitted)
// s2 (grn) - pe3 | 8 - on if ie bit on in command from fpga
// s3 (grn) - pe1 | 2 - blink on reply signal (received)
// s4 (yel) - pf6 | 64 - blink on cblc signal (received)
// s5 (yel) - pe2 | 4 - on from boot, off after first twi interrupt
//

static volatile uint8_t led_strobe_count = 0;
static volatile uint8_t led_reply_count = 0;
static volatile uint8_t led_cblc_count = 0;

void led_strobe_blink() { if (!led_strobe_count) led_strobe_count = MAX_LED_COUNT; }
void led_reply_blink() { if (!led_reply_count) led_reply_count = MAX_LED_COUNT; }
void led_cblc_blink() { if (!led_cblc_count) led_cblc_count = MAX_LED_COUNT; }

void led_strobe(uint8_t on) { if (on) PORTE.OUTSET=1; else PORTE.OUTCLR=1; }
void led_ie(uint8_t on) { if (on) PORTE.OUTSET=8; else PORTE.OUTCLR=8; }
void led_reply(uint8_t on) { if (on) PORTE.OUTSET=2; else PORTE.OUTCLR=2; }
void led_cblc(uint8_t on) { if (on) PORTF.OUTSET=64; else PORTF.OUTCLR=64; }
void led_notinitialized(uint8_t on) { if (on) PORTE.OUTSET=4; else PORTE.OUTCLR=4; }


// state date

static volatile uint8_t ie=0;
static volatile uint8_t reply=0;
static volatile uint8_t twi_waiting=0;
static volatile uint8_t twi_pass=0;
static volatile uint8_t twitrxid = 0;


// release the twi if a trx is waiting

static void releasetwi()
{
   if (twi_waiting) {
      TWI0.SCTRLA |= TWI_DIEN_bm | TWI_APIEN_bm;
      TWI0.SCTRLB=3;
      twi_waiting=0;
   }
}


// periodic interrupt
// release the twi if it's been waiting too long
// manage status leds

ISR(RTC_PIT_vect)
{
   static volatile uint8_t lasttwitrxid = 0;
   static volatile uint8_t runcount = 0;
   
   RTC.PITINTFLAGS = RTC_PI_bm;

   runcount++;
   if (runcount > UPDATE_INTERVAL_ONESEC) {
      if (lasttwitrxid == twitrxid) {
         releasetwi();
         reply=1;
      }
      lasttwitrxid = twitrxid;
      runcount = 0;
   }
   
   if (led_strobe_count > 0) {
      led_strobe_count--;
   }
   led_strobe(led_strobe_count >= MAX_LED_COUNT - (MAX_LED_COUNT/LED_DUTY));
   
   if (led_cblc_count > 0) {
      led_cblc_count--;
   } 
   led_cblc(led_cblc_count >= MAX_LED_COUNT - (MAX_LED_COUNT/LED_DUTY));
   
   if (led_reply_count > 0) {
      led_reply_count--;
   }
   led_reply(led_reply_count >= MAX_LED_COUNT - (MAX_LED_COUNT/LED_DUTY));
}


// port c service interrupt
// manage reply and release waiting twi trx

ISR(PORTC_PORT_vect)
{
   if (PORTC.INTFLAGS & 16) {
      led_cblc_blink();
   }
   if (PORTC.INTFLAGS & 32) {
      reply=1;
      led_reply_blink();
      releasetwi();
   }
   PORTC.INTFLAGS = PORTC.INTFLAGS;
}


// twi service interrupt

ISR(TWI0_TWIS_vect)
{
   volatile uint8_t ssta;
   static volatile uint8_t addr;
   static volatile uint8_t bb0, bb1;
   static volatile uint8_t bcount=0;
   
   led_notinitialized(0);
   twitrxid++;
   ssta=TWI0.SSTATUS;
  
// data interrupt
// pick up the bytes acc the number in bcount
   
   if (ssta & TWI_DIF_bm) {
      if (!(addr & 0x01)) {            // if this is a write transaction
         if (bcount == 1) {            // write trx, second byte
            bb1=TWI0.SDATA;            // get the byte
            TWI0.SCTRLB=2;             // end the transaction
            PORTA.OUT=bb1;             // set 2nd byte output
            PORTD.OUT=bb0;             // set 1st byte output
            if ((addr & 0x04) || (addr & 0x08)) {
               TCB2.CNT = 0;              // strobe pulse on tcb2
               TCB2.CTRLB = TCB_CCMPEN_bm | TCB_CNTMODE_SINGLE_gc;
               led_strobe_blink();
            }
         } 
         if (bcount == 0) {            // write trx, capture first byte
            bb0=TWI0.SDATA;            // capture byte
            TWI0.SCTRLB=3;             // continue trx
         }
      } else {
         if (bcount == 1) {
            TWI0.SCTRLB=2;
         }
         if (bcount == 0) {
            TWI0.SDATA= reply ? 0x01 : 0x00;
            reply=0;
            TWI0.SCTRLB=3;
         }         
      }
      bcount++;
   } 
   

// address interrupt

   if (ssta & TWI_APIF_bm) {
      addr=TWI0.SDATA;
      ie=addr & 0x02;
      led_ie(ie);
      if (!(addr & 0x01)) {            // if this is a write trx, then pass
         TWI0.SCTRLB=3;
      } else {                         // else setup for this twi to wait
         if (ie) {                     // but only if ie is set
            TWI0.SCTRLA=TWI0.SCTRLA & 0x3F;
            twi_waiting=1;
         } else {
            TWI0.SCTRLB=3;
         }
         TCB3.CNT = 0;
         TCB3.CTRLB = TCB_CCMPEN_bm | TCB_CNTMODE_SINGLE_gc;
      }
      bcount=0;
   }   
}


int main(void)
{
   uint8_t data_invert_pinctrl;
   uint8_t strobe_invert_pinctrl;

   // disable pins that aren't present on the -pf part
   PORTC.PIN7CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTC.PIN6CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN5CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN4CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN3CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN2CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN1CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN0CTRL=PORT_ISC_INPUT_DISABLE_gc;
   
   // set up port f - settings header and led s3 on pf6
   PORTF.DIR=64;
   PORTF.OUT=0;

   // set up port f pins 0 thru 5 - jumpers on dev board
   PORTF.PIN0CTRL=PORT_PULLUPEN_bm;
   PORTF.PIN1CTRL=PORT_PULLUPEN_bm;
   PORTF.PIN2CTRL=PORT_PULLUPEN_bm;
   PORTF.PIN3CTRL=PORT_PULLUPEN_bm;
   PORTF.PIN4CTRL=PORT_PULLUPEN_bm;
   PORTF.PIN5CTRL=PORT_PULLUPEN_bm;
   
   // read port f jumpers for data and strobe invert setting
   data_invert_pinctrl = PORTF.IN & 0x01 ? 0 : PORT_INVEN_bm;
   strobe_invert_pinctrl = PORTF.IN & 0x02 ? 0 : PORT_INVEN_bm;
   
   // set up port c pin 4 - cblc input
   PORTC.PIN4CTRL=PORT_ISC_RISING_gc;
   
   // set up port c pin 5 - reply input
   PORTC.PIN5CTRL=strobe_invert_pinctrl | (strobe_invert_pinctrl ? PORT_ISC_FALLING_gc : PORT_ISC_RISING_gc);
   
   // set up port a and d - outputs
   PORTA.DIR=255;
   PORTA.PIN0CTRL = data_invert_pinctrl;
   PORTA.PIN1CTRL = data_invert_pinctrl;
   PORTA.PIN2CTRL = data_invert_pinctrl;
   PORTA.PIN3CTRL = data_invert_pinctrl;
   PORTA.PIN4CTRL = data_invert_pinctrl;
   PORTA.PIN5CTRL = data_invert_pinctrl;
   PORTA.PIN6CTRL = data_invert_pinctrl;
   PORTA.PIN7CTRL = data_invert_pinctrl;
   PORTD.DIR=255;
   PORTD.PIN0CTRL = data_invert_pinctrl;
   PORTD.PIN1CTRL = data_invert_pinctrl;
   PORTD.PIN2CTRL = data_invert_pinctrl;
   PORTD.PIN3CTRL = data_invert_pinctrl;
   PORTD.PIN4CTRL = data_invert_pinctrl;
   PORTD.PIN5CTRL = data_invert_pinctrl;
   PORTD.PIN6CTRL = data_invert_pinctrl;
   PORTD.PIN7CTRL = data_invert_pinctrl;
   
   // set up twi
   PORTMUX.TWISPIROUTEA=PORTMUX_TWI0_ALT2_gc;              // set twi0 alternate pins: pc3+pc2
   PORTC.DIRSET=8;                                         // pc3 scl
   PORTC.DIRSET=4;                                         // pc2 sda
   PORTC.PIN3CTRL=PORT_PULLUPEN_bm;
   PORTC.PIN2CTRL=PORT_PULLUPEN_bm;

   TWI0.CTRLA=0x0c;
   TWI0.MCTRLA=0x0;

   TWI0.SADDR=0x80;                                        // our twi base address - the lower bits of the address are used for input signals
   TWI0.SADDRMASK=0x0e;                                    // space for 3 function bits. LSB is for the two-address mode, don't set that
   TWI0.SCTRLA=TWI_DIEN_bm |TWI_APIEN_bm | TWI_ENABLE_bm;

// set up port e - status leds
   PORTE.DIR=15;
   PORTE.OUT=0;
   
// set D3E - show twi not initialized
   led_notinitialized(1);

// set up real time clock interrupt
   RTC.CLKSEL = RTC_CLKSEL_INT32K_gc;
   RTC.PITINTCTRL = RTC_PI_bm;
   RTC.PITCTRLA = RTC_PERIOD_CYC64_gc | RTC_PITEN_bm;

// set up tcb2, pc0 for handshake pulse
   PORTC.DIRSET=1;
   PORTC.PIN0CTRL = strobe_invert_pinctrl;
   TCB2.CCMP = onemillisecond;
   TCB2.CTRLA = TCB_CLKSEL_CLKDIV1_gc | TCB_ENABLE_bm;

// set up tcb3, pc1 for debug sync pulse
   PORTMUX.TCBROUTEA=0x08;
   PORTC.DIRSET=2;
   PORTC.PIN1CTRL = 0;
   TCB3.CCMP = onemillisecond;
   TCB3.CTRLA = TCB_CLKSEL_CLKDIV1_gc | TCB_ENABLE_bm;

// power down mode
   SLPCTRL.CTRLA=SLPCTRL_SMODE_PDOWN_gc;

// enable interrupts
   sei();

// wait for interrupts
   while (1) {
      sleep_cpu();
   }
}

