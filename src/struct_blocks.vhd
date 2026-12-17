-------------------------------------------------------------------------------
-- Architecture 5 : elementary blocks of the structural datapath
--   reg_clr_en   : register with synchronous clear and enable     (used for R)
--   shreg_load2  : register with parallel load and shift-left-by-2 (used for D)
--   shreg_inv1   : register with synchronous clear and shift-left-by-1 with
--                  '1' entering on the LSB and conditional inversion (used for Y)
--   adder        : the ONLY arithmetic block, one w-bit adder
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
-- shreg_inv1 : w-bit register, synchronous clear, or
--              q <= (q(w-2..0) xor t) & '1'   (shift left by 1, '1' enters on
--              the LSB, the shifted bits are inverted when t = '1')
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity shreg_inv1 is
  generic (w : positive := 8);
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    clr   : in  std_logic;                          -- q <= 0
    shift : in  std_logic;                          -- shift + conditional inversion
    t     : in  std_logic;                          -- invert the shifted bits
    q     : out std_logic_vector(w-1 downto 0)
  );
end entity shreg_inv1;

architecture rtl of shreg_inv1 is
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
          q_int <= (q_int(w-2 downto 0) xor (w-2 downto 0 => t)) & '1';
        else
          q_int(0) <= '1';
        end if;
      end if;
    end if;
  end process;
  q <= q_int;
end architecture rtl;

-------------------------------------------------------------------------------
-- adder : w-bit adder, s = a + b  (the ONLY arithmetic block)
--   A plain addition: no add/sub control input, so each bit fits in one
--   logic element of the FPGA carry chain (no extra logic level in front).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity adder is
  generic (w : positive := 8);
  port (
    a : in  std_logic_vector(w-1 downto 0);
    b : in  std_logic_vector(w-1 downto 0);
    s : out std_logic_vector(w-1 downto 0)
  );
end entity adder;

architecture rtl of adder is
begin
  s <= std_logic_vector(unsigned(a) + unsigned(b));
end architecture rtl;
