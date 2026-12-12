--
-- Simulation stand-in for the generated litedram_core: makes the 75MHz user clock,
-- reports init_done after a few us, and answers the native port from a small memory
-- with a fixed latency. Main memory (64-bit words below 2**19) is mirrored every 1MB,
-- the ram disk area (2**19 and up) every 1MB too: enough for boot tests.
--
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity litedram_core is
   port(
      clk : in std_logic;
      rst : in std_logic;
      ddram_a : out std_logic_vector(12 downto 0);
      ddram_ba : out std_logic_vector(2 downto 0);
      ddram_cas_n : out std_logic;
      ddram_cke : out std_logic;
      ddram_clk_n : out std_logic;
      ddram_clk_p : out std_logic;
      ddram_cs_n : out std_logic;
      ddram_dm : out std_logic_vector(1 downto 0);
      ddram_dq : inout std_logic_vector(15 downto 0);
      ddram_dqs_n : inout std_logic_vector(1 downto 0);
      ddram_dqs_p : inout std_logic_vector(1 downto 0);
      ddram_odt : out std_logic;
      ddram_ras_n : out std_logic;
      ddram_reset_n : out std_logic;
      ddram_we_n : out std_logic;
      init_done : out std_logic;
      init_error : out std_logic;
      pll_locked : out std_logic;
      uart_rx : in std_logic;
      uart_tx : out std_logic;
      user_clk : out std_logic;
      user_rst : out std_logic;
      user_port_native_0_cmd_addr : in std_logic_vector(23 downto 0);
      user_port_native_0_cmd_ready : out std_logic;
      user_port_native_0_cmd_valid : in std_logic;
      user_port_native_0_cmd_we : in std_logic;
      user_port_native_0_rdata_data : out std_logic_vector(63 downto 0);
      user_port_native_0_rdata_ready : in std_logic;
      user_port_native_0_rdata_valid : out std_logic;
      user_port_native_0_wdata_data : in std_logic_vector(63 downto 0);
      user_port_native_0_wdata_ready : out std_logic;
      user_port_native_0_wdata_valid : in std_logic;
      user_port_native_0_wdata_we : in std_logic_vector(7 downto 0)
   );
end litedram_core;

architecture sim of litedram_core is
   signal uclk : std_logic := '0';
   signal urst : std_logic := '1';
   type mem_t is array(0 to 2**18 - 1) of std_logic_vector(63 downto 0);
   signal pending : boolean := false;
   signal p_we : std_logic;
   signal p_idx : integer;
   signal lat : integer := 0;
   signal have_wdata : boolean := false;
   signal wd : std_logic_vector(63 downto 0);
   signal wm : std_logic_vector(7 downto 0);
begin
   uclk <= not uclk after 6.667 ns;
   urst <= '0' after 200 ns;
   user_clk <= uclk;
   user_rst <= urst;
   pll_locked <= '1';
   init_done <= '0', '1' after 3 us;
   init_error <= '0';
   uart_tx <= '1';
   ddram_dq <= (others => 'Z');
   ddram_dqs_p <= (others => 'Z');
   ddram_dqs_n <= (others => 'Z');

   user_port_native_0_cmd_ready <= '1' when not pending else '0';
   user_port_native_0_wdata_ready <= '1' when not have_wdata else '0';

   process(uclk)
      variable mem : mem_t := (others => (others => '0'));
      variable a : unsigned(23 downto 0);
      variable i : integer;
   begin
      if rising_edge(uclk) then
         user_port_native_0_rdata_valid <= '0';
         if user_port_native_0_wdata_valid = '1' and not have_wdata then
            have_wdata <= true;
            wd <= user_port_native_0_wdata_data;
            wm <= user_port_native_0_wdata_we;
         end if;
         if not pending and user_port_native_0_cmd_valid = '1' then
            a := unsigned(user_port_native_0_cmd_addr);
            i := to_integer(a(16 downto 0));
            if a(19) = '1' then
               i := i + 2**17;
            end if;
            pending <= true;
            p_we <= user_port_native_0_cmd_we;
            p_idx <= i;
            lat <= 12;
         elsif pending then
            if lat /= 0 then
               lat <= lat - 1;
            elsif p_we = '0' then
               user_port_native_0_rdata_data <= mem(p_idx);
               user_port_native_0_rdata_valid <= '1';
               pending <= false;
            elsif have_wdata then
               for b in 0 to 7 loop
                  if wm(b) = '1' then
                     mem(p_idx)(8*b+7 downto 8*b) := wd(8*b+7 downto 8*b);
                  end if;
               end loop;
               have_wdata <= false;
               pending <= false;
            end if;
         end if;
      end if;
   end process;
end sim;
