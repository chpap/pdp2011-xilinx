#!/usr/bin/env python3
# Generate the Nexys A7 DDR2 core: litedram.gen with n4ddr2.yml, plus a smaller BIOS memtest
# (the SERV cpu that calibrates the DDR2 is slow; 64KB keeps the check and its retry).
#   python3 gen-n4.py n4ddr2.yml
import litedram.gen as gen

_init = gen.LiteDRAMCore.__init__

def _init_n4(self, *args, **kwargs):
    _init(self, *args, **kwargs)
    self.add_constant("SDRAM_MEMTEST_SIZE", 65536)

gen.LiteDRAMCore.__init__ = _init_n4
gen.main()
