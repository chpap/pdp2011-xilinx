-- Simulation stand-in for STARTUPE2: hands USRCCLKO (the flash clock) to the testbench.
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package startupe2_sim_pkg is
   signal sim_cclk : std_logic := '0';
end package;

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.startupe2_sim_pkg.all;

entity STARTUPE2 is
   port(
      CFGCLK : out std_logic;
      CFGMCLK : out std_logic;
      EOS : out std_logic;
      PREQ : out std_logic;
      CLK : in std_logic;
      GSR : in std_logic;
      GTS : in std_logic;
      KEYCLEARB : in std_logic;
      PACK : in std_logic;
      USRCCLKO : in std_logic;
      USRCCLKTS : in std_logic;
      USRDONEO : in std_logic;
      USRDONETS : in std_logic
   );
end STARTUPE2;

architecture sim of STARTUPE2 is
begin
   sim_cclk <= USRCCLKO;
   EOS <= '1';
end sim;
