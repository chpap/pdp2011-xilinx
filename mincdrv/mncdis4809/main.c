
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
#include <stdlib.h>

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


const uint32_t morsecode[38]={
   0b11100010,           // A
   0b111010101000,       // B
   0b11101000101000,     // C
   0b1110101000,         // D
   0b1110,               // E
   0b111010001010,       // F
   0b111010001000,       // G
   0b1110101010,         // H
   0b111010,             // I
   0b1110001000100010,   // J
   0b111000101000,       // K
   0b111010100010,       // L
   0b1110001000,         // M
   0b11101000,           // N
   0b11100010001000,     // O
   0b11101000100010,     // P
   0b1110001010001000,   // Q
   0b1110100010,         // R
   0b11101010,           // S
   0b111000,             // T
   0b1110001010,         // U
   0b111000101010,       // V
   0b111000100010,       // W
   0b11100010101000,     // X
   0b1110001000101000,   // Y
   0b11101010001000,     // Z
   0b1110001000100010001000, // 0
   0b11100010001000100010,   // 1
   0b111000100010001010,     // 2
   0b1110001000101010,       // 3
   0b11100010101010,         // 4
   0b111010101010,           // 5
   0b11101010101000,         // 6
   0b1110101010001000,       // 7
   0b111010100010001000,     // 8
   0b11101000100010001000,   // 9
   0b1111111,                // space
   0b111111111111111111111111111111     // pause - | character
} ;


uint32_t load_morsecode(char c)
{
   if (c>='a' && c<='z') {
      return morsecode[(uint8_t) c - (uint8_t) 'a'];
   }
   if (c>='A' && c<='Z') {
      return morsecode[(uint8_t) c - (uint8_t) 'A'];
   }
   if (c>='0' && c<='9') {
      return morsecode[26+ (uint8_t) c - (uint8_t) '0'];
   }
   if (c==' ') {
      return morsecode[36];
   }
   if (c=='|') {
      return morsecode[37];
   }
   return 0;
}

// periodic interrupt
// manage status leds

ISR(RTC_PIT_vect)
{
   static volatile uint16_t update_interval_count = UPDATE_INTERVAL_ONESEC;
   static volatile uint16_t sweepup = 1;
   static volatile uint16_t kitt4 = 1;
   static volatile uint8_t dir = 0;
   uint8_t did;

   RTC.PITINTFLAGS = RTC_PI_bm;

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

   did=0;
   if (update_interval_count > 0) {
      update_interval_count--;
   } else {
      uint8_t flags;

      flags = PORTF.IN;
      if (!(flags & 0x02)) {
         update_interval_count = UPDATE_INTERVAL_FAST/2;
         if (!(flags & 0x01)) {
            update_interval_count = UPDATE_INTERVAL_FAST*4;
         }
         if (!sweepup) {
            sweepup = 1;
         } else {
            sweepup = sweepup << 1;
         }
         PORTA.OUT = sweepup & 0xff;
         PORTD.OUT = (sweepup >> 8) & 0xff;
         did=1;
      }
      if (!(flags & 0x04)) {
         update_interval_count = UPDATE_INTERVAL_FAST;
         if (!(flags & 0x01)) {
            update_interval_count = UPDATE_INTERVAL_ONESEC;
         }
         if (!kitt4) {
            kitt4 = 0x0f00;
         }
         if (dir) {
            kitt4 = kitt4 << 1;
            if (kitt4 == 0x8000) {
               dir = 0;
            } else if (kitt4 == 0x000e) {
               kitt4 = 0x000f;
            } else if (kitt4 == 0x0006) {
               kitt4 = 0x0007;
            } else if (kitt4 == 0x0002) {
               kitt4 = 0x0003;
            }
         } else {
            kitt4 = kitt4 >> 1;
            if (kitt4 == 0x0001) {
               dir = 1;
            } else if (kitt4 == 0x7000) {
               kitt4 = 0xf000;
            } else if (kitt4 == 0x6000) {
               kitt4 = 0xe000;
            } else if (kitt4 == 0x4000) {
               kitt4 = 0xc000;
            }
         }
         PORTA.OUT = kitt4 & 0xff;
         PORTD.OUT = (kitt4 >> 8) & 0xff;
         did=1;
      }
      if (!(flags & 0x08)) {
         static volatile uint32_t tl[16] = { 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 };
         static volatile char *mp[16] = { "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "" };
         static char *msg[16] = {
            // 0
            "friends of space how are you all stop have you eaten yet question mark come visit us if you have time stop stop",
            // 1
            "greetings to the inhabitants of the universe from the third planet earth of the star sun",
            // 2
            "per aspera ad astra",
            // 3
            "deep down in louisiana close to new orleans|way back up in the woods among the evergreens|there stood a log cabin made of earth and wood|where lived a country boy named johnny b goode|who never ever learned to read or write so well|but he could play a guitar just like a ringing a bell",
            // 4
            "somebody set up us the bomb||||all your base are belong to us||||you have no chance to survive make your time||||move zig||||for great justice",
            // 5
            "halsningar fran en dataprogrammerare i den lilla universitetsstaden ithaca pa planeten jorden",
            // 6
            "selamat malam hadirin sekalian selamat berpisah dan sampai bertemu lagi dilain waktu",
            // 7
            "siya nibingelela maqhawe sinifisela inkonzo ende",
            // 8
            "witajcie istoty z zaswiatow",
            // 9
            "annyeong haseyo",
            // 10
            "hello friends from farland stop we in this land have sent you warm greeting to you all stop stop",
            // 11
            "assuli",
            // 12
            "salvete quicumque estis bonam erga vos voluntatem habemus et pacem per astra ferimus",
            // 13
            "ayubowan",
            // 14
            "tanti auguri e saluti",
            // 15
            "hello from the children of planet earth"
         } ;

         int i;

         update_interval_count = UPDATE_INTERVAL_FAST*2;
         if (!(flags & 0x01)) {
            update_interval_count = UPDATE_INTERVAL_ONESEC;
         }
         for (i=0; i<16; i++) {
            if (!*mp[i]) {
               if ((rand() & 0x7ff) == 171) {
                  mp[i]=msg[i];
               }
            }
            if (tl[i]==0) {
               if (*mp[i]) {
                  tl[i] = load_morsecode(*mp[i]);
                  mp[i]++;
               }
            }
            if ((tl[i] & 0x01) || (!tl[i])) {
               if (i<8) {
                  PORTA.OUTCLR = (1<<i);
               } else {
                  PORTD.OUTCLR = (1 << (i-8));
               }
            } else {
               if (i<8) {
                  PORTA.OUTSET = (1<<i);
               } else {
                  PORTD.OUTSET = (1 << (i-8));
               }
            }
            tl[i] = tl[i] >> 1;
         }
         did=1;
      }
      if (!(flags & 0x10)) {
         static uint16_t i=0;

         update_interval_count = UPDATE_INTERVAL_FAST;
         if (!(flags & 0x01)) {
            update_interval_count = UPDATE_INTERVAL_ONESEC;
         }
         if (i==0xffff) {
            i=0;
         } else {
            i = (i << 1) | 0x0001;
         }
         PORTA.OUT = i & 0xff;
         PORTD.OUT = (i >> 8) & 0xff;
         did=1;
      }
      if (!did) {
         uint16_t i;

         update_interval_count = UPDATE_INTERVAL_FAST*2;
         if (!(flags & 0x01)) {
            update_interval_count = UPDATE_INTERVAL_ONESEC;
         }

         i=rand();
         PORTA.OUT = i & 0xff;
         PORTD.OUT = (i >> 8) & 0xff;
      }
      TCB2.CNT = 0;                    // strobe pulse on tcb2
      TCB2.CTRLB = TCB_CCMPEN_bm | TCB_CNTMODE_SINGLE_gc;
      led_strobe_blink();
   }
}


// port c service interrupt
// manage reply and release waiting twi trx

ISR(PORTC_PORT_vect)
{
   if (PORTC.INTFLAGS & 16) {
      led_cblc_blink();
   }
   if (PORTC.INTFLAGS & 32) {
      led_reply_blink();
   }
   PORTC.INTFLAGS = PORTC.INTFLAGS;
}



int main(void)
{
   const uint8_t data_invert_pinctrl = 0;//PORT_INVEN_bm;
   const uint8_t strobe_invert_pinctrl = 0; //PORT_INVEN_bm;

   // disable pins that aren't present on the -pf part
   PORTC.PIN7CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTC.PIN6CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN5CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN4CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN3CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN2CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN1CTRL=PORT_ISC_INPUT_DISABLE_gc;
   PORTB.PIN0CTRL=PORT_ISC_INPUT_DISABLE_gc;

   // set up port c pin 4 - cblc input
   PORTC.PIN4CTRL=PORT_ISC_RISING_gc;

   // set up port c pin 5 - reply input
   PORTC.PIN5CTRL=strobe_invert_pinctrl | (strobe_invert_pinctrl ? PORT_ISC_FALLING_gc : PORT_ISC_RISING_gc);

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

   // set up port a and d - outputs
   PORTA.DIR=255;
   PORTA.OUT=0;
   PORTA.PIN0CTRL = data_invert_pinctrl;
   PORTA.PIN1CTRL = data_invert_pinctrl;
   PORTA.PIN2CTRL = data_invert_pinctrl;
   PORTA.PIN3CTRL = data_invert_pinctrl;
   PORTA.PIN4CTRL = data_invert_pinctrl;
   PORTA.PIN5CTRL = data_invert_pinctrl;
   PORTA.PIN6CTRL = data_invert_pinctrl;
   PORTA.PIN7CTRL = data_invert_pinctrl;
   PORTD.DIR=255;
   PORTD.OUT=0;
   PORTD.PIN0CTRL = data_invert_pinctrl;
   PORTD.PIN1CTRL = data_invert_pinctrl;
   PORTD.PIN2CTRL = data_invert_pinctrl;
   PORTD.PIN3CTRL = data_invert_pinctrl;
   PORTD.PIN4CTRL = data_invert_pinctrl;
   PORTD.PIN5CTRL = data_invert_pinctrl;
   PORTD.PIN6CTRL = data_invert_pinctrl;
   PORTD.PIN7CTRL = data_invert_pinctrl;

   // set up port e - status leds
   PORTE.DIR=15;
   PORTE.OUT=0;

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

