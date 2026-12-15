-------------------------------------------------------------------------------
-- Architecture 5 : elementary blocks of the structural datapath
--   reg_clr_en   : register with synchronous clear and enable     (used for R)
--   shreg_load2  : register with parallel load and shift-left-by-2 (used for D)
--   shreg_clr1   : register with synchronous clear and shift-left-by-1,
--                  serial input on the LSB                         (used for Z)
--   addsub       : the ONLY arithmetic block, one adder/subtracter
-------------------------------------------------------------------------------

-------------------------------------------------------------------------------
-- reg_clr_en : w-bit register, synchronous clear has priority over enable
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity reg_clr_en is
  generic (w : positive := 8);
  port (
    clk   : in  std_logic;
    reset : in  std_logic;                          -- asynchronous, active high
    clr   : in  std_logic;                          -- synchronous clear
    en    : in  std_logic;                          -- load enable
    d     : in  std_logic_vector(w-1 downto 0);
    q     : out std_logic_vector(w-1 downto 0)
  );
end entity reg_clr_en;

architecture rtl of reg_clr_en is
begin
  process (clk, reset)
  begin
    if reset = '1' then
      q <= (others => '0');
    elsif rising_edge(clk) then
      if clr = '1' then
        q <= (others => '0');
      elsif en = '1' then
        q <= d;
      end if;
    end if;
  end process;
end architecture rtl;

-------------------------------------------------------------------------------
-- shreg_load2 : w-bit register, parallel load or shift left by 2 (zeros in)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity shreg_load2 is
  generic (w : positive := 8);
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    load  : in  std_logic;                          -- q <= d
    shift : in  std_logic;                          -- q <= q * 4
    d     : in  std_logic_vector(w-1 downto 0);
    q     : out std_logic_vector(w-1 downto 0)
  );
end entity shreg_load2;

architecture rtl of shreg_load2 is
  signal q_int : std_logic_vector(w-1 downto 0);
begin
  process (clk, reset)
  begin
    if reset = '1' then
      q_int <= (others => '0');
    elsif rising_edge(clk) then
      if load = '1' then
        q_int <= d;
      elsif shift = '1' then
        q_int <= q_int(w-3 downto 0) & "00";
      end if;
    end if;
  end process;
  q <= q_int;
end architecture rtl;

-------------------------------------------------------------------------------
-- shreg_clr1 : w-bit register, synchronous clear or shift left by 1,
--              serial input bit_in enters on the LSB
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity shreg_clr1 is
  generic (w : positive := 8);
  port (
    clk    : in  std_logic;
    reset  : in  std_logic;
    clr    : in  std_logic;                         -- q <= 0
    shift  : in  std_logic;                         -- q <= 2q + bit_in
    bit_in : in  std_logic;
    q      : out std_logic_vector(w-1 downto 0)
  );
end entity shreg_clr1;

architecture rtl of shreg_clr1 is
  signal q_int : std_logic_vector(w-1 downto 0);
begin
  process (clk, reset)
  begin
    if reset = '1' then
      q_int <= (others => '0');
    elsif rising_edge(clk) then
      if clr = '1' then
        q_int <= (others => '0');
      elsif shift = '1' then
        if w > 1 then
          q_int <= q_int(w-2 downto 0) & bit_in;
        else
          q_int(0) <= bit_in;
        end if;
      end if;
    end if;
  end process;
  q <= q_int;
end architecture rtl;

-------------------------------------------------------------------------------
-- addsub : w-bit adder / subtracter, ONE carry chain
--   sub = '0' : s = a + b
--   sub = '1' : s = a - b = a + not(b) + 1
--   The carry-in is injected with one extra LSB so that a single adder is
--   built:  (a & '1') + ((b xor sub) & sub), result bits w downto 1.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity addsub is
  generic (w : positive := 8);
  port (
    a   : in  std_logic_vector(w-1 downto 0);
    b   : in  std_logic_vector(w-1 downto 0);
    sub : in  std_logic;
    s   : out std_logic_vector(w-1 downto 0)
  );
end entity addsub;

architecture rtl of addsub is
  signal b_x : std_logic_vector(w-1 downto 0);
  signal sum : unsigned(w downto 0);
begin
  b_x <= b xor (b'range => sub);                      -- invert b when subtracting
  sum <= unsigned(a & '1') + unsigned(b_x & sub);     -- carry-in = sub
  s   <= std_logic_vector(sum(w downto 1));
end architecture rtl;
